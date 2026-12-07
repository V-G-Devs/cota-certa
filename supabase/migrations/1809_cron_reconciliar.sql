-- F16.9 (PGX-364): reconciliação das cobranças do modo automático (beta) a cada 2 minutos.
-- Cobre webhook perdido, webhook antes do registro da cobrança e resposta perdida na criação.
-- O job só chama a Edge com o recurso `abacatepay_beta` ligado e com trabalho pendente; a URL e o
-- token são lidos do Vault na hora (`url_funcoes` e `token_servico`, os mesmos dos outros jobs), e o
-- texto em cron.job não leva token.

-- Cobranças abertas do automático, até 30 min depois de vencer. entrada_recebida_em é o instante do
-- primeiro webhook autenticado da cobrança (L-75); null quando nenhum chegou.
create function interno.cobrancas_para_reconciliar(p_limite int)
returns table (pagamento_id uuid, cobranca_ref text, conexao_id uuid, expira_em timestamptz,
  entrada_recebida_em timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.cobranca_ref, p.conta_ref::uuid, p.expira_em,
         (select min(e.recebida_em) from public.entrada_webhook e
           where e.cobranca_ref = p.cobranca_ref and e.conta_ref = p.conta_ref and e.estado <> 'quarentena')
    from public.pagamento p
   where p.meio = 'pix_abacatepay' and p.cobranca_ref is not null and p.conta_ref is not null
     and p.estado in ('aguardando', 'informado', 'verificando')
     and p.expira_em + interval '30 minutes' > pg_catalog.now()
   order by p.criado_em
   limit greatest(coalesce(p_limite, 0), 0);
$$;

-- Conexões desconectadas sem cobrança aberta que ainda guardam segredos: a Edge remove o webhook no
-- provedor e apaga os segredos do Vault.
create function interno.conexoes_para_limpar()
returns table (id uuid, webhook_ref text)
language sql
stable
security definer
set search_path = ''
as $$
  select c.id, c.webhook_ref
    from public.conexao_abacatepay c
   where c.status in ('desconectada', 'erro') and c.segredos_apagados_em is null
     and interno.cobrancas_abertas_conexao(c.id) = 0
   order by c.criada_em;
$$;

create function interno.disparar_reconciliacao()
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text;
  v_token text;
begin
  if not interno.recurso_ligado(null, 'abacatepay_beta') then
    return null;
  end if;
  if not exists (select 1 from interno.cobrancas_para_reconciliar(1))
     and not exists (select 1 from public.entrada_webhook e
                      where (e.estado = 'recebida' and e.recebida_em < pg_catalog.now() - interval '2 minutes')
                         or (e.estado = 'erro' and e.proxima_tentativa_em <= pg_catalog.now()))
     and not exists (select 1 from interno.pagamentos_sem_cobranca(pg_catalog.now() - interval '1 hour'))
     and not exists (select 1 from interno.conexoes_para_limpar()) then
    return null;
  end if;

  select s.decrypted_secret into v_url from vault.decrypted_secrets s where s.name = 'url_funcoes' limit 1;
  select s.decrypted_secret into v_token from vault.decrypted_secrets s where s.name = 'token_servico' limit 1;
  if v_url is null or v_url = '' or v_token is null or v_token = '' then
    return null;
  end if;

  return net.http_post(
    url := pg_catalog.rtrim(v_url, '/') || '/reconciliar_cobrancas',
    body := '{}'::jsonb,
    headers := pg_catalog.jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || v_token)
  );
end;
$$;

revoke execute on function interno.cobrancas_para_reconciliar(int), interno.conexoes_para_limpar(),
  interno.disparar_reconciliacao()
  from public, anon, authenticated;
grant execute on function interno.cobrancas_para_reconciliar(int), interno.conexoes_para_limpar(),
  interno.disparar_reconciliacao()
  to service_role;

select cron.schedule('reconciliar_cobrancas', '*/2 * * * *', 'select interno.disparar_reconciliacao()');
