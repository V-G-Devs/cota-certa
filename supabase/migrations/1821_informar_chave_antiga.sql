-- PGX-463: depois da troca de chave, "Já paguei" achava o pagamento informado na chave antiga e
-- devolvia sucesso sem gravar nada na tentativa nova. Agora recusa com ja_informado_chave_antiga;
-- o organizador concilia o pagamento antigo. Na mesma chave, repetir continua idempotente.

create or replace function public.informar_pagamento(p_reserva_id uuid)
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

  select k.* into v_chave_vig
    from public.chave_pix_historico k
   where k.bolao_id = b.id
     and k.vigente_desde is not null
     and k.vigente_ate is null
   order by k.versao desc
   limit 1;

  -- Idempotente pelo estado: já informado devolve o mesmo resultado.
  -- PGX-463: informado numa chave que já foi trocada não vale como sucesso para a chave nova.
  select p.* into v_pag
    from public.pagamento p
   where p.reserva_id = p_reserva_id and p.estado = 'informado'
   order by p.criado_em desc, p.id desc
   limit 1;
  if found then
    if v_chave_vig.id is not null
       and v_pag.recebedor_versao_id is not null
       and v_pag.recebedor_versao_id is distinct from v_chave_vig.id then
      perform interno.falhar('ja_informado_chave_antiga');
    end if;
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
