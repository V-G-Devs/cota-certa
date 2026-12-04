-- A F03 já tem o executor, o agendamento, as retentativas e a remoção do Auth.
-- Na F15, separe o que pode ser apagado agora das obrigações que precisam ser preservadas.
create or replace function interno.impedimentos_exclusao(p_perfil_id uuid)
returns table (bolao_id uuid, bolao_nome text, motivo text, liberacao_prevista timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  with obrigacoes as (
    select b.id, 'organiza_bolao_em_andamento'::text as motivo, 1 as prioridade
      from public.bolao b where b.organizador_id = p_perfil_id
       and (b.estado not in ('rascunho', 'encerrado', 'cancelado') or exists (
         select 1 from public.ajuste_cota a where a.bolao_id = b.id and a.estado in ('pendente', 'parcial')
       ))
    union all
    select b.id, 'participa_bolao_em_andamento', 2
      from public.participante p join public.bolao b on b.id = p.bolao_id
     where p.perfil_id = p_perfil_id and (
       (b.estado not in ('rascunho', 'encerrado', 'cancelado') and exists (
         select 1 from public.cota c where c.titular_id = p.id and c.estado = 'paga'
       )) or exists (
         select 1 from public.pagamento pg where pg.bolao_id = b.id and pg.titular_perfil_id = p_perfil_id
          and pg.estado in ('informado', 'verificando', 'divergente', 'verificacao_pendente')
       ) or exists (
         select 1 from public.ajuste_cota a where a.bolao_id = b.id and a.titular_origem_id = p.id
          and a.estado in ('pendente', 'parcial')
       ) or exists (
         select 1 from public.premio_participante pp join public.rateio r on r.id = pp.rateio_id
          where pp.participante_id = p.id and r.estado = 'confirmado'
            and pp.estado in ('a_pagar', 'enviado', 'contestado')
       )
     )
  )
  select b.id, b.nome, o.motivo,
         c.sorteio_previsto_em + pg_catalog.make_interval(days => (public.config_vigente(b.id)).prazo_resgate_dias)
    from (select distinct on (o.id) o.id, o.motivo from obrigacoes o order by o.id, o.prioridade) o
    join public.bolao b on b.id = o.id join public.concurso c on c.id = b.concurso_id
   order by 4, 2;
$$;

create function interno.limpar_participacoes_exclusao(p_perfil_id uuid, p_bloqueados uuid[])
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_reserva record;
  v_cota record;
  v_liberou boolean := false;
  v_privados int;
begin
  for v_reserva in
    select r.id from public.reserva r
      join public.participante p on p.id = r.participante_id
      join public.bolao b on b.id = r.bolao_id
     where p.perfil_id = p_perfil_id and b.estado = 'aberto' and r.estado = 'ativa'
       and not exists (
         select 1 from public.pagamento pg where pg.reserva_id = r.id
          and pg.estado not in ('criado', 'aguardando', 'expirado', 'cancelado', 'nao_localizado')
       )
       and not exists (select 1 from public.cota c where c.reserva_id = r.id and c.estado = 'paga')
     order by r.bolao_id, r.id
  loop
    for v_cota in select c.id from public.cota c where c.reserva_id = v_reserva.id loop
      perform interno.revogar_verificacao_cota(v_cota.id);
    end loop;
    update public.cota c set estado = 'livre', reserva_id = null, titular_id = null, nota_compartilhamento = null
     where c.reserva_id = v_reserva.id;
    update public.reserva r set estado = 'expirada' where r.id = v_reserva.id;
    update public.pagamento pg set estado = 'expirado'
     where pg.reserva_id = v_reserva.id and pg.estado in ('criado', 'aguardando');
    v_liberou := true;
  end loop;

  delete from public.participante_privado pp using public.participante p
   where pp.participante_id = p.id and p.perfil_id = p_perfil_id and p.bolao_id <> all (p_bloqueados);
  get diagnostics v_privados = row_count;
  update public.participante p set nome_curto = 'Participante removido'
   where p.perfil_id = p_perfil_id and p.bolao_id <> all (p_bloqueados)
     and p.nome_curto <> 'Participante removido';
  update public.fila_entrada f set estado = 'cancelada'
    from public.participante p where f.participante_id = p.id and p.perfil_id = p_perfil_id
      and f.estado in ('aguardando', 'ofertada');
  return v_liberou or v_privados > 0;
end;
$$;

create or replace function interno.executar_exclusao(p_pedido_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.pedido_privacidade;
  v_impedimentos jsonb := '[]'::jsonb;
  v_bloqueados uuid[];
  v_data timestamptz;
  v_limpou boolean := false;
begin
  select pp.* into v from public.pedido_privacidade pp where pp.id = p_pedido_id for update;
  if not found then
    perform interno.falhar('pedido_nao_encontrado');
  end if;
  if v.estado = 'concluido' then
    return v.estado;
  end if;

  if v.perfil_id is not null then
    perform b.id from public.bolao b
     where b.organizador_id = v.perfil_id
        or exists (select 1 from public.participante p where p.bolao_id = b.id and p.perfil_id = v.perfil_id)
        or exists (select 1 from public.bolao_papel bp where bp.bolao_id = b.id and bp.perfil_id = v.perfil_id)
     order by b.id for update;
    perform 1 from public.perfil p where p.id = v.perfil_id for update;
    v_impedimentos := interno.impedimentos_json(v.perfil_id);
    select coalesce(pg_catalog.array_agg((i ->> 'bolao_id')::uuid), '{}'::uuid[]),
           pg_catalog.max((i ->> 'liberacao_prevista')::timestamptz)
      into v_bloqueados, v_data from pg_catalog.jsonb_array_elements(v_impedimentos) i;
    v_limpou := interno.limpar_participacoes_exclusao(v.perfil_id, v_bloqueados);
  end if;

  if pg_catalog.jsonb_array_length(v_impedimentos) > 0 then
    update public.pedido_privacidade pp
       set estado = 'agendado', impedimentos = v_impedimentos, liberacao_prevista = v_data,
           ultima_falha = null, ultima_falha_em = null
     where pp.id = v.id;
    if v_limpou then
      perform interno.registrar_auditoria_equipe(null, 'sistema', 'exclusao_parcial', 'privacidade', v.id, null, 'ok');
    end if;
    return 'agendado';
  end if;

  if v.perfil_id is not null then
    delete from public.dispositivo_push d where d.perfil_id = v.perfil_id;
    perform interno.desvincular_titular(v.perfil_id);
  end if;
  update public.pedido_privacidade pp
     set estado = 'concluido', concluido_em = pg_catalog.now(), impedimentos = '[]'::jsonb,
         liberacao_prevista = null, retido = '["aceites_de_documentos","historico_dos_boloes"]'::jsonb,
         ultima_falha = null, ultima_falha_em = null
   where pp.id = v.id;
  perform interno.registrar_auditoria_equipe(null, 'sistema', 'exclusao_executada', 'privacidade', v.id, null, 'ok');
  return 'concluido';
end;
$$;

revoke execute on function interno.impedimentos_exclusao(uuid), interno.limpar_participacoes_exclusao(uuid, uuid[]),
  interno.executar_exclusao(uuid) from public, anon, authenticated, service_role, cota_equipe;
