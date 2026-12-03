-- F06.3: informar_pagamento ("Já paguei") com idempotência pelo estado, evento e aviso ao organizador.

create function interno.proximo_txid(p_bolao_id uuid, p_reserva_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_codigo text;
  v_min_cota int;
  v_base text;
  v_txid text;
  v_k int;
begin
  select pg_catalog.upper(c.codigo) into v_codigo
    from public.convite c
   where c.bolao_id = p_bolao_id
     and c.finalidade = 'participacao'
     and c.revogado_em is null
     and (c.expira_em is null or c.expira_em > pg_catalog.now())
   order by c.criado_em desc
   limit 1;
  v_codigo := coalesce(v_codigo, 'BOLAO');

  select pg_catalog.min(c.numero) into v_min_cota
    from public.cota c
   where c.reserva_id = p_reserva_id;

  v_base := v_codigo || 'C'
    || case when coalesce(v_min_cota, 0) < 10 then '0' || coalesce(v_min_cota, 0)::text
            else v_min_cota::text end;

  v_txid := v_base;
  if exists (select 1 from public.pagamento p where p.bolao_id = p_bolao_id and p.txid = v_txid) then
    v_k := 2;
    loop
      v_txid := v_base || 'R' || v_k::text;
      exit when not exists (select 1 from public.pagamento p where p.bolao_id = p_bolao_id and p.txid = v_txid);
      v_k := v_k + 1;
    end loop;
  end if;
  return v_txid;
end;
$$;

create function public.informar_pagamento(p_reserva_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_reserva public.reserva;
  b public.bolao;
  v_part public.participante;
  v_chave_vig public.chave_pix_historico;
  v_pag public.pagamento;
  v_qtd_cotas int;
  v_txid text;
begin
  select r.* into v_reserva from public.reserva r where r.id = p_reserva_id;
  if not found then
    perform interno.falhar('reserva_inexistente');
  end if;

  b := public.travar_bolao(v_reserva.bolao_id);
  select r.* into v_reserva from public.reserva r where r.id = p_reserva_id;

  select pa.* into v_part from public.participante pa where pa.id = v_reserva.participante_id;
  if v_part.perfil_id is distinct from v_perfil then
    perform interno.falhar('sem_permissao');
  end if;

  perform interno.exigir_sem_suspensao(v_perfil, b.id);

  -- Já confirmado?
  if exists (
    select 1 from public.pagamento p
     where p.reserva_id = p_reserva_id and p.estado = 'confirmado'
  ) then
    perform interno.falhar('pagamento_ja_confirmado');
  end if;

  if v_reserva.estado <> 'ativa' then
    perform interno.falhar('reserva_nao_ativa');
  end if;

  -- Idempotente pelo estado: já informado devolve o mesmo resultado.
  select p.* into v_pag
    from public.pagamento p
   where p.reserva_id = p_reserva_id and p.estado = 'informado'
   order by p.criado_em desc, p.id desc
   limit 1;
  if found then
    return pg_catalog.jsonb_build_object(
      'pagamento_id', v_pag.id,
      'estado', 'informado',
      'informado_em', v_pag.informado_em
    );
  end if;

  -- Janela: bolão aberto, ou fechado antes de conciliacao_ate (D-01).
  if not (
    b.estado = 'aberto'
    or (b.estado = 'fechado' and b.conciliacao_ate is not null and pg_catalog.now() < b.conciliacao_ate)
  ) then
    perform interno.falhar('prazo_conciliacao_encerrado');
  end if;

  select k.* into v_chave_vig
    from public.chave_pix_historico k
   where k.bolao_id = b.id
     and k.vigente_desde is not null
     and k.vigente_ate is null
   order by k.versao desc
   limit 1;

  -- Tentativa mais recente em aguardando (preferindo a da versão vigente).
  select p.* into v_pag
    from public.pagamento p
   where p.reserva_id = p_reserva_id
     and p.estado = 'aguardando'
   order by (p.recebedor_versao_id is not distinct from v_chave_vig.id) desc,
            p.criado_em desc, p.id desc
   limit 1;

  if found then
    update public.pagamento p
       set estado = 'informado',
           informado_em = pg_catalog.now()
     where p.id = v_pag.id
     returning * into v_pag;
  else
    v_txid := interno.proximo_txid(b.id, v_reserva.id);
    insert into public.pagamento (
      bolao_id, reserva_id, recebedor_versao_id, meio, estado,
      valor_esperado_ct, txid, expira_em, informado_em
    )
    values (
      b.id, v_reserva.id, v_chave_vig.id, 'pix_chave', 'informado',
      v_reserva.total_ct, v_txid, v_reserva.expira_em, pg_catalog.now()
    )
    returning * into v_pag;

    update public.cota c
       set estado = 'aguardando_pagamento'
     where c.reserva_id = v_reserva.id
       and c.estado = 'reservada';
  end if;

  select pg_catalog.count(*)::int into v_qtd_cotas
    from public.cota c
   where c.reserva_id = v_reserva.id;

  perform public.registrar_evento(
    b.id, 'pagamento_informado', v_perfil,
    pg_catalog.jsonb_build_object('cotas', coalesce(v_qtd_cotas, 0))
  );

  perform interno.enfileirar_aviso(
    b.organizador_id,
    'pagamento_informado',
    b.id,
    'pagamento:' || v_pag.id::text || ':informado',
    pg_catalog.jsonb_build_object(
      'nome', v_part.nome_curto,
      'valor_ct', v_pag.valor_esperado_ct,
      'txid', coalesce(v_pag.txid, '')
    )
  );

  return pg_catalog.jsonb_build_object(
    'pagamento_id', v_pag.id,
    'estado', 'informado',
    'informado_em', v_pag.informado_em
  );
end;
$$;

comment on function public.informar_pagamento(uuid) is 'rpc:autenticado';

revoke execute on function interno.proximo_txid(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.informar_pagamento(uuid) from public, anon, authenticated;
grant execute on function public.informar_pagamento(uuid) to authenticated;
