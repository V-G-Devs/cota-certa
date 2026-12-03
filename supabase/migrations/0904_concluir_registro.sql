-- F09.4: a declaração parcial e as devoluções são gravadas na mesma transação.
alter table public.ajuste_cota drop constraint ajuste_cota_tipo_check;
alter table public.ajuste_cota add constraint ajuste_cota_tipo_check check (tipo in (
  'desistencia', 'fora_do_jogo', 'verificacao', 'excesso',
  'duplicidade', 'transferencia', 'cancelamento', 'nao_registrado',
  'devolucao_fora_do_jogo', 'devolucao_cancelamento', 'devolucao_jogo_nao_registrado'
));

create function public.concluir_registro(
  p_bolao_id uuid, p_valor_pago_ct bigint, p_nao_registrados uuid[], p_motivo text, p_chave text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_lista public.lista_jogos;
  v_agora timestamptz;
  v_ator uuid;
  v_escopo text := 'concluir_registro:' || p_bolao_id;
  v_motivo text := nullif(pg_catalog.btrim(p_motivo), '');
  v_declarados uuid[] := array(select x from pg_catalog.unnest(p_nao_registrados) x order by x);
  v_ordens int[];
  v_pendentes int[];
  v_registrados int;
  v_total int;
  v_esperado_ct bigint;
  v_devolucao_ct bigint;
  v_diferenca_ct bigint;
  v_parcelas bigint[];
  v_parcelas_evento jsonb;
  v_titular record;
  v_resultado jsonb;
begin
  b := public.travar_bolao(p_bolao_id);
  perform public.exigir_papel(p_bolao_id, array['organizador']);

  if p_chave is null or pg_catalog.char_length(p_chave) not between 8 and 200 then
    perform interno.falhar('chave_invalida');
  end if;
  if not public.executar_idempotente(p_chave, v_escopo, pg_catalog.jsonb_build_object(
    'valor_pago_ct', p_valor_pago_ct, 'nao_registrados', v_declarados, 'motivo', v_motivo)) then
    return interno.resultado_comando(p_chave, v_escopo);
  end if;

  if b.estado <> 'montado' then
    perform interno.falhar('estado_invalido');
  end if;
  v_agora := interno.agora();
  if v_agora >= (select c.sorteio_previsto_em from public.concurso c where c.id = b.concurso_id) then
    perform interno.falhar('prazo_encerrado');
  end if;
  if p_valor_pago_ct is null or p_valor_pago_ct < 0 then
    perform interno.falhar('valor_pago_invalido');
  end if;

  select l.* into v_lista from public.lista_jogos l
   where l.bolao_id = p_bolao_id and l.selada_em is not null;
  if not found then
    perform interno.falhar('lista_nao_selada');
  end if;

  with jogos as (
    select j.ordem, j.custo_ct, r.custo_real_ct,
           coalesce(r.status in ('registrado', 'corrigido'), false) as registrado,
           j.id = any(v_declarados) as declarado
      from public.jogo j
      left join interno.registro_vigente rv on rv.jogo_id = j.id
      left join public.registro_jogo r on r.jogo_id = j.id and r.versao = rv.versao
     where j.lista_id = v_lista.id
  )
  select pg_catalog.count(*),
         pg_catalog.count(*) filter (where registrado),
         pg_catalog.array_agg(ordem order by ordem) filter (where declarado and not registrado),
         pg_catalog.array_agg(ordem order by ordem) filter (where not registrado and declarado is not true),
         coalesce(pg_catalog.sum(coalesce(custo_real_ct, custo_ct)) filter (where registrado), 0),
         coalesce(pg_catalog.sum(custo_ct) filter (where declarado and not registrado), 0)
    into v_total, v_registrados, v_ordens, v_pendentes, v_esperado_ct, v_devolucao_ct
    from jogos;

  if coalesce(pg_catalog.cardinality(v_ordens), 0) <> pg_catalog.cardinality(v_declarados) then
    perform interno.falhar('particao_invalida');
  end if;
  if v_pendentes is not null then
    perform interno.falhar('registro_incompleto', pg_catalog.to_jsonb(v_pendentes)::text);
  end if;
  if v_registrados = 0 then
    perform interno.falhar('nenhuma_aposta_registrada');
  end if;
  if v_ordens is not null and v_motivo is null then
    perform interno.falhar('motivo_obrigatorio');
  end if;
  if pg_catalog.char_length(v_motivo) > 500 then
    perform interno.falhar('motivo_invalido');
  end if;

  v_ator := interno.perfil_atual();
  if v_devolucao_ct > 0 then
    insert into public.registro_jogo (jogo_id, versao, status, volante, declarado_em, motivo, ator_id)
    select j.id, coalesce(r.versao, 0) + 1, 'nao_registrado', r.volante, v_agora, v_motivo, v_ator
      from public.jogo j left join interno.registro_vigente r on r.jogo_id = j.id
     where j.lista_id = v_lista.id and j.id = any(v_declarados);

    select interno.distribuir_maior_resto(v_devolucao_ct,
             pg_catalog.array_agg(ce.peso order by ce.numero), pg_catalog.array_agg(ce.numero order by ce.numero))
      into v_parcelas
      from public.cota_elegivel ce
     where ce.fechamento_id = v_lista.fechamento_id;

    with cotas as (
      select ce.cota_id, ce.numero, c.reserva_id, coalesce(c.titular_id, ce.titular_id) as titular_id,
             v_parcelas[pg_catalog.row_number() over (order by ce.numero)] as valor_ct
        from public.cota_elegivel ce join public.cota c on c.id = ce.cota_id
       where ce.fechamento_id = v_lista.fechamento_id
    ), ajustes as (
      insert into public.ajuste_cota (bolao_id, cota_id, reserva_id, tipo, valor_ct, estado,
        titular_origem_id, motivo, chave_fato)
      select p_bolao_id, c.cota_id, c.reserva_id, 'devolucao_jogo_nao_registrado', c.valor_ct, 'pendente',
             c.titular_id, v_motivo, 'registro_nao_registrado:' || c.cota_id
        from cotas c where c.valor_ct > 0
      returning cota_id, valor_ct
    )
    select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('cota_numero', c.numero, 'valor_ct', a.valor_ct)
                                order by c.numero)
      into v_parcelas_evento
      from ajustes a join cotas c on c.cota_id = a.cota_id;

    perform public.registrar_evento(p_bolao_id, 'jogos_nao_registrados_declarados', v_ator,
      pg_catalog.jsonb_build_object('ordens', v_ordens, 'total_ct', v_devolucao_ct, 'motivo', v_motivo));
    perform public.registrar_evento(p_bolao_id, 'devolucao_proporcional_calculada', v_ator,
      pg_catalog.jsonb_build_object('total_ct', v_devolucao_ct, 'parcelas', v_parcelas_evento));
  end if;

  v_diferenca_ct := p_valor_pago_ct - v_esperado_ct;
  update public.bolao set estado = 'registrado' where id = p_bolao_id;
  perform public.registrar_evento(p_bolao_id, 'registro_concluido', v_ator,
    pg_catalog.jsonb_build_object('registrados', v_registrados, 'valor_pago_ct', p_valor_pago_ct,
      'esperado_ct', v_esperado_ct, 'diferenca_ct', v_diferenca_ct));

  perform interno.enfileirar_aviso_membros(p_bolao_id, 'registro_concluido',
    'bolao:' || p_bolao_id || ':registro_concluido',
    pg_catalog.jsonb_build_object('jogos', v_registrados, 'total', v_total), array['participante', 'coorganizador']);
  if v_devolucao_ct > 0 then
    for v_titular in
      select a.titular_origem_perfil_id as perfil_id, pg_catalog.sum(a.valor_ct) as valor_ct
        from public.ajuste_cota a
       where a.bolao_id = p_bolao_id and a.tipo = 'devolucao_jogo_nao_registrado'
         and a.titular_origem_perfil_id is not null
       group by a.titular_origem_perfil_id
    loop
      perform interno.enfileirar_aviso(v_titular.perfil_id, 'jogos_nao_registrados', p_bolao_id,
        'bolao:' || p_bolao_id || ':nao_registrados',
        pg_catalog.jsonb_build_object('jogos', pg_catalog.cardinality(v_ordens), 'valor_ct', v_titular.valor_ct));
    end loop;
  end if;

  v_resultado := pg_catalog.jsonb_build_object(
    'estado', 'registrado', 'registrados', v_registrados, 'nao_registrados', coalesce(pg_catalog.cardinality(v_ordens), 0),
    'esperado_ct', v_esperado_ct, 'valor_pago_ct', p_valor_pago_ct, 'diferenca_ct', v_diferenca_ct, 'devolucao_total_ct', v_devolucao_ct);
  perform interno.gravar_resultado_comando(p_chave, v_escopo, v_resultado);
  return v_resultado;
end;
$$;

comment on function public.concluir_registro(uuid, bigint, uuid[], text, text) is 'rpc:autenticado';
revoke execute on function public.concluir_registro(uuid, bigint, uuid[], text, text) from public, anon, authenticated;
grant execute on function public.concluir_registro(uuid, bigint, uuid[], text, text) to authenticated;
