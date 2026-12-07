-- F16.2 (PGX-221): conexão do organizador com a própria conta AbacatePay (D-07, D-11).
-- A chave de API e o segredo do webhook ficam só no Supabase Vault; a tabela guarda as referências.
-- Vínculo com os pagamentos: pagamento.conta_ref = conexao_abacatepay.id (texto). A AbacatePay não
-- expõe um id de conta, e o webhook chega com ?conexao=<id> (F16.7).
-- Fora da publicação supabase_realtime (01 §7). RLS ligado, sem leitura direta pelo cliente.

create table public.conexao_abacatepay (
  id uuid primary key default gen_random_uuid(),
  organizador_id uuid not null references public.perfil(id),
  ambiente text not null check (ambiente in ('producao', 'dev')),
  segredo_ref uuid not null,
  webhook_ref text null,
  webhook_segredo_ref uuid not null,
  saque_declarado_ausente boolean not null check (saque_declarado_ausente),
  taxa_politica text not null check (taxa_politica in ('organizador', 'orcamento')),
  status text not null default 'testando' check (status in ('testando', 'ativa', 'desconectada', 'erro')),
  criada_em timestamptz not null default now(),
  ativada_em timestamptz null,
  desconectada_em timestamptz null,
  motivo_desconexao text null check (char_length(motivo_desconexao) <= 200),
  segredos_apagados_em timestamptz null
);
create unique index conexao_abacatepay_em_andamento_idx on public.conexao_abacatepay (organizador_id, ambiente)
  where status in ('testando', 'ativa');

alter table public.conexao_abacatepay enable row level security;
revoke all on public.conexao_abacatepay from public, anon, authenticated, service_role, cota_equipe;

-- Grava a chave e o segredo do webhook no Vault e cria a conexão em `testando`.
create function interno.guardar_conexao_abacatepay(p_organizador_id uuid, p_ambiente text, p_chave text,
  p_webhook_segredo text, p_saque_declarado_ausente boolean, p_taxa_politica text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid := gen_random_uuid();
  v_chave_ref uuid;
  v_segredo_ref uuid;
begin
  if not public.no_beta_abacatepay(p_organizador_id) then
    perform interno.falhar('recurso_desligado');
  end if;
  if p_saque_declarado_ausente is distinct from true then
    perform interno.falhar('declaracao_saque_obrigatoria');
  end if;
  if p_ambiente is null or p_ambiente not in ('producao', 'dev') then
    perform interno.falhar('campo_invalido', 'ambiente');
  end if;
  if p_taxa_politica is null or p_taxa_politica not in ('organizador', 'orcamento') then
    perform interno.falhar('campo_invalido', 'taxa_politica');
  end if;
  if coalesce(pg_catalog.length(p_chave), 0) not between 10 and 500 then
    perform interno.falhar('campo_invalido', 'chave');
  end if;
  if coalesce(pg_catalog.length(p_webhook_segredo), 0) < 32 then  -- mínimo da AbacatePay
    perform interno.falhar('campo_invalido', 'webhook_segredo');
  end if;
  if exists (select 1 from public.conexao_abacatepay c
              where c.organizador_id = p_organizador_id and c.ambiente = p_ambiente
                and c.status in ('testando', 'ativa')) then
    perform interno.falhar('conexao_em_andamento');
  end if;
  v_chave_ref := vault.create_secret(p_chave, 'abacatepay:' || v_id || ':chave', 'F16 chave do organizador');
  v_segredo_ref := vault.create_secret(p_webhook_segredo, 'abacatepay:' || v_id || ':webhook',
    'F16 segredo do webhook');
  insert into public.conexao_abacatepay (id, organizador_id, ambiente, segredo_ref, webhook_segredo_ref,
    saque_declarado_ausente, taxa_politica)
  values (v_id, p_organizador_id, p_ambiente, v_chave_ref, v_segredo_ref, true, p_taxa_politica);
  return v_id;
end;
$$;

create function interno.ler_segredos_conexao(p_conexao_id uuid)
returns table (chave text, webhook_segredo text)
language sql
stable
security definer
set search_path = ''
as $$
  select k.decrypted_secret, w.decrypted_secret
    from public.conexao_abacatepay c
    join vault.decrypted_secrets k on k.id = c.segredo_ref
    join vault.decrypted_secrets w on w.id = c.webhook_segredo_ref
   where c.id = p_conexao_id and c.segredos_apagados_em is null;
$$;

create function interno.ativar_conexao_abacatepay(p_conexao_id uuid, p_webhook_ref text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_status text;
begin
  select c.status into v_status from public.conexao_abacatepay c where c.id = p_conexao_id for update;
  if v_status is null then
    perform interno.falhar('conexao_inexistente');
  elsif v_status = 'ativa' then
    return;                                             -- idempotente (webhook e reconciliação)
  elsif v_status <> 'testando' then
    perform interno.falhar('conexao_inativa');
  end if;
  update public.conexao_abacatepay c
     set status = 'ativa', ativada_em = pg_catalog.now(), webhook_ref = coalesce(p_webhook_ref, c.webhook_ref)
   where c.id = p_conexao_id;
end;
$$;

-- Guarda a referência do webhook criado no provedor (antes da ativação).
create function interno.definir_webhook_conexao(p_conexao_id uuid, p_webhook_ref text)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.conexao_abacatepay c set webhook_ref = p_webhook_ref where c.id = p_conexao_id;
$$;

-- Cobranças abertas (aguardando ou verificando) feitas com esta conexão.
create function interno.cobrancas_abertas_conexao(p_conexao_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::int from public.pagamento p
   where p.conta_ref = p_conexao_id::text and p.cobranca_ref is not null
     and p.estado in ('aguardando', 'verificando');
$$;

-- Apaga do Vault os segredos de uma conexão desconectada sem cobranças abertas. Devolve se apagou.
create function interno.apagar_segredos_conexao(p_conexao_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare v_c public.conexao_abacatepay;
begin
  select * into v_c from public.conexao_abacatepay c where c.id = p_conexao_id for update;
  if v_c.id is null or v_c.status not in ('desconectada', 'erro') or v_c.segredos_apagados_em is not null
     or interno.cobrancas_abertas_conexao(p_conexao_id) > 0 then
    return false;
  end if;
  delete from vault.secrets s where s.id in (v_c.segredo_ref, v_c.webhook_segredo_ref);
  update public.conexao_abacatepay c set segredos_apagados_em = pg_catalog.now() where c.id = p_conexao_id;
  return true;
end;
$$;

-- testando/ativa → desconectada. Mantém os segredos enquanto houver cobrança aberta (a reconciliação
-- ainda precisa consultar com a chave); devolve quantas ficaram abertas.
create function interno.desconectar_conexao_abacatepay(p_conexao_id uuid, p_motivo text)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status text;
  v_abertas int;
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
  v_abertas := interno.cobrancas_abertas_conexao(p_conexao_id);
  if v_abertas = 0 then
    perform interno.apagar_segredos_conexao(p_conexao_id);
  end if;
  return v_abertas;
end;
$$;

-- Conexão do próprio organizador, sem segredo nenhum. Só a mais recente por ambiente.
create function public.ler_minha_conexao_abacatepay()
returns table (id uuid, status text, ambiente text, saque_declarado_ausente boolean, taxa_politica text,
  ativada_em timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select distinct on (c.ambiente) c.id, c.status, c.ambiente, c.saque_declarado_ausente, c.taxa_politica, c.ativada_em
    from public.conexao_abacatepay c
    join public.perfil p on p.id = c.organizador_id
   where p.auth_id = auth.uid()
   order by c.ambiente, c.criada_em desc;
$$;
comment on function public.ler_minha_conexao_abacatepay() is 'rpc:autenticado';

revoke execute on function interno.guardar_conexao_abacatepay(uuid, text, text, text, boolean, text),
  interno.ler_segredos_conexao(uuid),
  interno.ativar_conexao_abacatepay(uuid, text),
  interno.definir_webhook_conexao(uuid, text),
  interno.cobrancas_abertas_conexao(uuid),
  interno.apagar_segredos_conexao(uuid),
  interno.desconectar_conexao_abacatepay(uuid, text)
  from public, anon, authenticated;
grant execute on function interno.guardar_conexao_abacatepay(uuid, text, text, text, boolean, text),
  interno.ler_segredos_conexao(uuid),
  interno.ativar_conexao_abacatepay(uuid, text),
  interno.definir_webhook_conexao(uuid, text),
  interno.cobrancas_abertas_conexao(uuid),
  interno.apagar_segredos_conexao(uuid),
  interno.desconectar_conexao_abacatepay(uuid, text)
  to service_role;
revoke execute on function public.ler_minha_conexao_abacatepay() from public, anon;
grant execute on function public.ler_minha_conexao_abacatepay() to authenticated;
