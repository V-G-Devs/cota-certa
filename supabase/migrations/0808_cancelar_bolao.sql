-- F08.9: cancelar_bolao até o selo (inclusive nas 2 h) ou após o selo sem apostas registradas
-- (D-13.3, Review Focus 5). Cria uma devolução pendente por cota paga, revoga convites, cancela
-- reservas ativas e avisa os membros pela F14.1, preservando lista selada e histórico.

-- Permite estado 'cancelada' em reserva (mantendo os estados anteriores da F05).
alter table public.reserva drop constraint if exists reserva_estado_check;
alter table public.reserva add constraint reserva_estado_check
  check (estado in ('ativa', 'expirada', 'desistente', 'convertida', 'cancelada'));

-- Gancho substituído pela F09 para consultar registro_jogo.
create function interno.tem_aposta_registrada(p_bolao_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select false;
$$;

create function public.cancelar_bolao(p_bolao_id uuid, p_motivo text, p_chave text)
returns public.bolao
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_perfil uuid;
  v_motivo text;
  v_escopo text;
  v_cotas_a_devolver int := 0;
  v_total_ct bigint := 0;
  v_ba record;
  v_reserva_id uuid;
  v_pag_id uuid;
begin
  b := public.travar_bolao(p_bolao_id);
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  v_perfil := interno.perfil_atual();

  v_motivo := pg_catalog.btrim(coalesce(p_motivo, ''));
  if pg_catalog.char_length(v_motivo) < 5 then
    perform interno.falhar('motivo_obrigatorio');
  end if;

  if p_chave is null or pg_catalog.char_length(p_chave) not between 8 and 200 then
    perform interno.falhar('chave_invalida');
  end if;

  v_escopo := 'cancelar_bolao:' || p_bolao_id::text;
  if not public.executar_idempotente(
    p_chave,
    v_escopo,
    pg_catalog.jsonb_build_object('bolao_id', p_bolao_id::text, 'motivo', v_motivo)
  ) then
    b.semente_cifrada := null;
    return b;
  end if;

  if b.estado = 'montado' then
    if interno.tem_aposta_registrada(p_bolao_id) then
      perform interno.falhar('cancelamento_com_aposta_registrada');
    end if;
  elsif b.estado not in ('rascunho', 'aberto', 'fechado') then
    perform interno.falhar('estado_invalido');
  end if;

  -- Congela config se estava em rascunho (bolao_config_congelada_check).
  update public.bolao x
     set estado = 'cancelado',
         cancelado_motivo = v_motivo,
         config_versao_id = coalesce(x.config_versao_id, (public.config_vigente(p_bolao_id)).id)
   where x.id = p_bolao_id
   returning * into b;

  -- Revoga convites ativos.
  update public.convite c
     set revogado_em = interno.agora()
   where c.bolao_id = p_bolao_id
     and c.revogado_em is null;

  -- Cancela entradas abertas na fila / pedidos de aprovação.
  update public.fila_entrada f
     set estado = 'cancelada',
         decidido_em = interno.agora()
   where f.bolao_id = p_bolao_id
     and f.estado in ('aguardando', 'ofertada');

  -- Uma devolução pendente por cota paga (Review Focus 5).
  for v_ba in
    select ba.cota_id, ba.numero, ba.titular_id, ba.valor_ct
      from interno.base_atual(p_bolao_id) ba
     order by ba.numero asc
  loop
    select c.reserva_id into v_reserva_id
      from public.cota c
     where c.id = v_ba.cota_id;

    select pc.pagamento_id into v_pag_id
      from public.pagamento_cota pc
     where pc.cota_id = v_ba.cota_id and pc.ativo
     limit 1;

    insert into public.ajuste_cota (
      bolao_id, reserva_id, cota_id, pagamento_id, tipo, valor_ct, estado,
      titular_origem_id, motivo, chave_fato
    )
    values (
      p_bolao_id, v_reserva_id, v_ba.cota_id, v_pag_id, 'devolucao_cancelamento', v_ba.valor_ct, 'pendente',
      v_ba.titular_id, v_motivo, 'cancelamento:' || v_ba.cota_id::text
    )
    on conflict (bolao_id, chave_fato) do nothing;

    perform public.registrar_evento(
      p_bolao_id,
      'devolucao_pendente',
      v_perfil,
      pg_catalog.jsonb_build_object(
        'cota_id', v_ba.cota_id,
        'tipo', 'devolucao_cancelamento',
        'valor_ct', v_ba.valor_ct
      )
    );

    v_cotas_a_devolver := v_cotas_a_devolver + 1;
    v_total_ct := v_total_ct + v_ba.valor_ct;
  end loop;

  -- Cancela reservas ativas e pagamentos ainda em aberto (não confirmados).
  update public.reserva r
     set estado = 'cancelada'
   where r.bolao_id = p_bolao_id
     and r.estado = 'ativa';

  update public.pagamento p
     set estado = 'cancelado'
   where p.bolao_id = p_bolao_id
     and p.estado in ('criado', 'aguardando');

  perform public.registrar_evento(
    p_bolao_id,
    'bolao_cancelado',
    v_perfil,
    pg_catalog.jsonb_build_object(
      'motivo', v_motivo,
      'cotas_a_devolver', v_cotas_a_devolver,
      'total_ct', v_total_ct
    )
  );

  perform interno.enfileirar_aviso_membros(
    p_bolao_id,
    'bolao_cancelado',
    'bolao:' || p_bolao_id::text || ':cancelado',
    pg_catalog.jsonb_build_object('motivo', v_motivo),
    array['participante', 'coorganizador']
  );

  perform interno.gravar_resultado_comando(
    p_chave,
    v_escopo,
    pg_catalog.jsonb_build_object('estado', 'cancelado', 'cotas_a_devolver', v_cotas_a_devolver)
  );

  b.semente_cifrada := null;
  return b;
end;
$$;

comment on function public.cancelar_bolao(uuid, text, text) is 'rpc:autenticado';

revoke execute on function interno.tem_aposta_registrada(uuid) from public, anon, authenticated;
grant execute on function interno.tem_aposta_registrada(uuid) to service_role;

revoke execute on function public.cancelar_bolao(uuid, text, text) from public, anon, authenticated;
grant execute on function public.cancelar_bolao(uuid, text, text) to authenticated;
