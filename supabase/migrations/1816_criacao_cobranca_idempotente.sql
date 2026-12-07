-- E4/S4-B: o POST ao provedor só pode começar após uma reserva persistida.
-- Uma resposta perdida não libera outro POST para o mesmo pagamento.
alter table public.pagamento add column criacao_iniciada_em timestamptz;

create index pagamento_criacao_pendente_recebedor_idx
  on public.pagamento (recebedor_versao_id, expira_em)
  where criacao_iniciada_em is not null and cobranca_ref is null;

create function interno.reservar_criacao_cobranca(p_pagamento_id uuid, p_conexao_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_con public.conexao_abacatepay;
  v_pag public.pagamento;
  v_ctx record;
begin
  -- Mesma trava da desconexão: ou ela vê a reserva, ou a Edge vê que a conexão já fechou.
  select * into v_con from public.conexao_abacatepay c where c.id = p_conexao_id for update;
  if v_con.status is distinct from 'ativa' or v_con.segredos_apagados_em is not null then
    return 'conexao_inativa';
  end if;

  select * into v_pag from public.pagamento p where p.id = p_pagamento_id for update;
  select * into v_ctx from interno.contexto_cobranca(p_pagamento_id);
  if v_ctx.modo is distinct from 'automatico' or v_ctx.conexao_id is distinct from p_conexao_id then
    return 'conexao_inativa';
  elsif v_ctx.no_beta is not true then
    return 'recurso_desligado';
  elsif v_pag.cobranca_ref is not null or v_pag.criacao_iniciada_em is not null then
    return 'ocupada';
  elsif v_pag.estado not in ('aguardando', 'informado') or v_pag.expira_em is null
        or v_pag.expira_em < pg_catalog.clock_timestamp() + interval '5 minutes' then
    return 'reserva_quase_vencida';
  end if;

  update public.pagamento set criacao_iniciada_em = pg_catalog.clock_timestamp()
   where id = p_pagamento_id;
  return 'reservada';
end;
$$;

-- A limpeza mantém a chave para recuperar um POST de resposta perdida até o fim da janela
-- de reconciliação da cobrança. O marcador continua impedindo outro POST mesmo depois disso.
create or replace function interno.criacoes_em_andamento_conexao(p_conexao_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::int
    from public.pagamento p
    join public.chave_pix_historico k on k.id = p.recebedor_versao_id
   where k.conexao_id = p_conexao_id and p.criacao_iniciada_em is not null
     and p.cobranca_ref is null and p.expira_em > pg_catalog.now() - interval '30 minutes';
$$;

create or replace function interno.registrar_cobranca_externa(p_pagamento_id uuid, p_cobranca_ref text, p_conta_ref text,
  p_expira_em timestamptz, p_taxa_ct bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_pag public.pagamento; v_con public.conexao_abacatepay;
begin
  if coalesce(pg_catalog.btrim(p_cobranca_ref), '') = '' or coalesce(pg_catalog.btrim(p_conta_ref), '') = '' then
    perform interno.falhar('campo_invalido', 'cobranca_ref');
  end if;

  -- A desconexão conta criações pendentes e cobranças registradas sob a mesma trava.
  -- O registro não pode trocar a categoria durante essa contagem nem usar uma conta já limpa.
  select c.* into v_con
    from public.pagamento p
    join public.chave_pix_historico k on k.id = p.recebedor_versao_id
    join public.conexao_abacatepay c on c.id = k.conexao_id
   where p.id = p_pagamento_id and c.id::text = p_conta_ref
   for update of c;
  select * into v_pag from public.pagamento p where p.id = p_pagamento_id for update;
  if v_pag.id is null then
    perform interno.falhar('pagamento_inexistente');
  end if;
  if v_pag.cobranca_ref is not null then
    if v_pag.cobranca_ref = p_cobranca_ref and v_pag.conta_ref = p_conta_ref then
      return;
    end if;
    perform interno.falhar('cobranca_ja_registrada');
  end if;
  if v_con.id is null or v_con.segredos_apagados_em is not null then
    perform interno.falhar('conexao_inativa');
  end if;
  -- E2: uma tentativa pode expirar antes da reconciliação de uma resposta perdida.
  if v_pag.estado not in ('aguardando', 'informado', 'expirado') then
    perform interno.falhar('pagamento_nao_aguarda');
  end if;
  update public.pagamento p
     set meio = 'pix_abacatepay', cobranca_ref = p_cobranca_ref, conta_ref = p_conta_ref,
         taxa_ct = p_taxa_ct,
         expira_em = least(coalesce(p_expira_em, p.expira_em), coalesce(p.expira_em, p_expira_em))
   where p.id = p_pagamento_id;
end;
$$;

revoke execute on function interno.reservar_criacao_cobranca(uuid, uuid),
  interno.criacoes_em_andamento_conexao(uuid) from public, anon, authenticated;
grant execute on function interno.reservar_criacao_cobranca(uuid, uuid),
  interno.criacoes_em_andamento_conexao(uuid) to service_role;
