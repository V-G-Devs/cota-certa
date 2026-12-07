-- F16.5 (PGX-261): cobrança Pix na conta AbacatePay do organizador (modo automático, beta).
-- O preparar_pagamento da F06 continua igual (cria/reusa o `pagamento`); a Edge gerar_pix_cota
-- consulta o contexto e, no automático, cria a cobrança e a registra aqui.
-- Automático = bolao.modo_pix = 'automatico' e versão do recebedor ligada a uma conexão (conexao_id).

create function interno.contexto_cobranca(p_pagamento_id uuid)
returns table (
  modo text,
  no_beta boolean,
  conexao_id uuid,
  conexao_status text,
  cobranca_ref text,
  valor_ct bigint,
  expira_em timestamptz,
  nome_recebedor text,
  estado text
)
language sql
stable
security definer
set search_path = ''
as $$
  select case when b.modo_pix = 'automatico' and k.conexao_id is not null then 'automatico' else 'simples' end,
         public.no_beta_abacatepay(b.organizador_id),
         k.conexao_id,
         c.status,
         p.cobranca_ref,
         p.valor_esperado_ct,
         p.expira_em,
         k.nome_recebedor,
         p.estado
    from public.pagamento p
    join public.bolao b on b.id = p.bolao_id
    left join public.chave_pix_historico k on k.id = p.recebedor_versao_id
    left join public.conexao_abacatepay c on c.id = k.conexao_id
   where p.id = p_pagamento_id;
$$;

-- Idempotente pela mesma cobrança; outra cobrança no mesmo pagamento é erro (a Edge procura pela
-- referência antes de criar, então só chega aqui por defeito).
create function interno.registrar_cobranca_externa(p_pagamento_id uuid, p_cobranca_ref text, p_conta_ref text,
  p_expira_em timestamptz, p_taxa_ct bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_pag public.pagamento;
begin
  if coalesce(pg_catalog.btrim(p_cobranca_ref), '') = '' or coalesce(pg_catalog.btrim(p_conta_ref), '') = '' then
    perform interno.falhar('campo_invalido', 'cobranca_ref');
  end if;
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
  if v_pag.estado not in ('aguardando', 'informado') then
    perform interno.falhar('pagamento_nao_aguarda');
  end if;
  update public.pagamento p
     set meio = 'pix_abacatepay', cobranca_ref = p_cobranca_ref, conta_ref = p_conta_ref,
         taxa_ct = p_taxa_ct,
         expira_em = least(coalesce(p_expira_em, p.expira_em), coalesce(p.expira_em, p_expira_em))
   where p.id = p_pagamento_id;
end;
$$;

-- Tentativas do automático sem cobrança registrada (resposta perdida antes de registrar).
create function interno.pagamentos_sem_cobranca(p_desde timestamptz)
returns setof public.pagamento
language sql
stable
security definer
set search_path = ''
as $$
  select p.*
    from public.pagamento p
    join public.bolao b on b.id = p.bolao_id
    join public.chave_pix_historico k on k.id = p.recebedor_versao_id
   where b.modo_pix = 'automatico' and k.conexao_id is not null
     and p.cobranca_ref is null and p.estado = 'aguardando' and p.criado_em >= p_desde
   order by p.criado_em;
$$;

revoke execute on function interno.contexto_cobranca(uuid),
  interno.registrar_cobranca_externa(uuid, text, text, timestamptz, bigint),
  interno.pagamentos_sem_cobranca(timestamptz)
  from public, anon, authenticated;
grant execute on function interno.contexto_cobranca(uuid),
  interno.registrar_cobranca_externa(uuid, text, text, timestamptz, bigint),
  interno.pagamentos_sem_cobranca(timestamptz)
  to service_role;

-- A Edge só abre a conexão direta (contexto + AbacatePay) quando o bolão é automático: o modo simples,
-- caminho crítico da Virada, continua com uma única chamada ao banco.
create or replace function public.servico_preparar_pagamento(
  p_reserva_id uuid,
  p_auth_id uuid,
  p_chave_repeticao text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid;
  v_resultado jsonb;
begin
  select p.id into v_perfil from public.perfil p where p.auth_id = p_auth_id;
  if v_perfil is null then
    perform interno.falhar('sem_permissao');
  end if;
  v_resultado := interno.preparar_pagamento(p_reserva_id, v_perfil, p_chave_repeticao);
  return v_resultado || pg_catalog.jsonb_build_object('modo_pix',
    (select b.modo_pix from public.reserva r join public.bolao b on b.id = r.bolao_id where r.id = p_reserva_id));
end;
$$;
