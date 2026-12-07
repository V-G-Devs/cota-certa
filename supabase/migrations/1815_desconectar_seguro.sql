-- PGX-404: desconectar preserva a chave para a reconciliação e para remover o webhook.

-- A contagem por conexão e o lote do cron usam a mesma janela e os mesmos estados.
create function interno.cobrancas_reconciliaveis(p_conta_ref text)
returns setof public.pagamento
language sql
stable
security definer
set search_path = ''
as $$
  select p.*
    from public.pagamento p
   where p.meio = 'pix_abacatepay' and p.cobranca_ref is not null and p.conta_ref is not null
     and (p_conta_ref is null or p.conta_ref = p_conta_ref)
     and p.estado in ('aguardando', 'informado', 'verificando', 'verificacao_pendente', 'expirado', 'cancelado')
     and p.expira_em + interval '30 minutes' > pg_catalog.now()
     and not exists (select 1 from public.ajuste_cota a
                      where a.pagamento_id = p.id and a.chave_fato = 'duplicado:' || p.id::text);
$$;

create or replace function interno.cobrancas_para_reconciliar(p_limite int)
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
    from interno.cobrancas_reconciliaveis(null) p
   order by p.criado_em
   limit greatest(coalesce(p_limite, 0), 0);
$$;

create or replace function interno.cobrancas_abertas_conexao(p_conexao_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select case when p_conexao_id is null then 0
              else (select count(*)::int from interno.cobrancas_reconciliaveis(p_conexao_id::text))
         end;
$$;

create or replace function interno.desconectar_conexao_abacatepay(p_conexao_id uuid, p_motivo text)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare v_status text;
begin
  select c.status into v_status from public.conexao_abacatepay c where c.id = p_conexao_id for update;
  if v_status is null then
    perform interno.falhar('conexao_inexistente');
  elsif v_status not in ('testando', 'ativa') then
    perform interno.falhar('conexao_inativa');
  end if;
  update public.conexao_abacatepay c
     set status = 'desconectada', desconectada_em = pg_catalog.now(),
         motivo_desconexao = pg_catalog.left(pg_catalog.btrim(coalesce(p_motivo, '')), 200)
   where c.id = p_conexao_id;

  -- Desconectada com segredos_apagados_em nulo representa limpeza pendente.
  return interno.cobrancas_abertas_conexao(p_conexao_id);
end;
$$;

-- Falhas no provedor deixam o marcador nulo para o cron tentar de novo.
create or replace function interno.conexoes_para_limpar()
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

-- A Edge informa a referência cuja remoção o provedor confirmou (ou nulo se não havia webhook).
-- A trava revalida a referência e as cobranças antes de apagar o Vault, inclusive em retentativas.
create function interno.apagar_segredos_conexao(p_conexao_id uuid, p_webhook_ref text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare v_c public.conexao_abacatepay;
begin
  select * into v_c from public.conexao_abacatepay c where c.id = p_conexao_id for update;
  if v_c.id is null or v_c.status not in ('desconectada', 'erro') or v_c.segredos_apagados_em is not null
     or v_c.webhook_ref is distinct from p_webhook_ref
     or interno.cobrancas_abertas_conexao(p_conexao_id) > 0 then
    return false;
  end if;
  delete from vault.secrets s where s.id in (v_c.segredo_ref, v_c.webhook_segredo_ref);
  update public.conexao_abacatepay c set segredos_apagados_em = pg_catalog.now() where c.id = p_conexao_id;
  return true;
end;
$$;

drop function interno.apagar_segredos_conexao(uuid);

revoke execute on function interno.cobrancas_reconciliaveis(text),
  interno.apagar_segredos_conexao(uuid, text) from public, anon, authenticated;
grant execute on function interno.apagar_segredos_conexao(uuid, text) to service_role;
