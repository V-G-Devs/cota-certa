-- F16.6 (PGX-364): entradas de webhook persistidas antes do 200, idempotentes e com quarentena.
-- payload_min só com {event, transparent: {id, amount, status}}: nada de nome, CPF ou e-mail do pagador.
-- RLS ligado, sem acesso de anon/authenticated; fora do Realtime.

create table public.entrada_webhook (
  id uuid primary key default gen_random_uuid(),
  provedor text not null check (provedor = 'abacatepay'),
  ambiente text not null check (ambiente in ('producao', 'dev')),
  conta_ref text not null,
  evento_ref text not null check (char_length(evento_ref) between 1 and 200),
  digest bytea not null check (octet_length(digest) = 32),
  tipo text not null check (char_length(tipo) between 1 and 100),
  cobranca_ref text null,
  estado text not null default 'recebida'
    check (estado in ('recebida', 'processando', 'processada', 'erro', 'quarentena', 'ignorada')),
  tentativas int not null default 0 check (tentativas >= 0),
  proxima_tentativa_em timestamptz null,
  erro text null check (char_length(erro) <= 200),
  payload_min jsonb not null default '{}' check (jsonb_typeof(payload_min) = 'object'),
  recebida_em timestamptz not null default now(),
  processada_em timestamptz null,
  unique (provedor, ambiente, conta_ref, evento_ref)
);
create index entrada_webhook_fila_idx on public.entrada_webhook (estado, proxima_tentativa_em);
create index entrada_webhook_cobranca_idx on public.entrada_webhook (cobranca_ref) where cobranca_ref is not null;

alter table public.entrada_webhook enable row level security;
revoke all on public.entrada_webhook from public, anon, authenticated, service_role, cota_equipe;

create function interno.registrar_entrada_webhook(p_provedor text, p_ambiente text, p_conta_ref text,
  p_evento_ref text, p_digest bytea, p_tipo text, p_cobranca_ref text, p_payload_min jsonb)
returns table (id uuid, nova boolean, estado text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_existente public.entrada_webhook;
  v_n int;
  v_id uuid;
begin
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('entrada_webhook:' || p_conta_ref || ':' || p_evento_ref));
  select * into v_existente from public.entrada_webhook e
   where e.provedor = p_provedor and e.ambiente = p_ambiente and e.conta_ref = p_conta_ref
     and e.evento_ref = p_evento_ref;
  if v_existente.id is null then
    insert into public.entrada_webhook (provedor, ambiente, conta_ref, evento_ref, digest, tipo, cobranca_ref, payload_min)
    values (p_provedor, p_ambiente, p_conta_ref, p_evento_ref, p_digest, p_tipo, p_cobranca_ref,
            coalesce(p_payload_min, '{}'::jsonb))
    returning entrada_webhook.id into v_id;
    return query select v_id, true, 'recebida'::text;
    return;
  end if;
  if v_existente.digest = p_digest then
    return query select v_existente.id, false, v_existente.estado;
    return;
  end if;
  -- Mesmo id de evento com corpo diferente: guarda em quarentena, sem efeito no pagamento.
  select count(*)::int + 1 into v_n from public.entrada_webhook e
   where e.provedor = p_provedor and e.ambiente = p_ambiente and e.conta_ref = p_conta_ref
     and e.evento_ref like p_evento_ref || ':conflito:%';
  insert into public.entrada_webhook (provedor, ambiente, conta_ref, evento_ref, digest, tipo, cobranca_ref,
    payload_min, estado)
  values (p_provedor, p_ambiente, p_conta_ref, p_evento_ref || ':conflito:' || v_n, p_digest, p_tipo,
          p_cobranca_ref, coalesce(p_payload_min, '{}'::jsonb), 'quarentena')
  returning entrada_webhook.id into v_id;
  perform interno.abrir_ocorrencia_sistema(null, 'webhook_quarentena', 'alta',
    pg_catalog.jsonb_build_object('entrada_id', v_id, 'conta_ref', p_conta_ref, 'evento_ref', p_evento_ref));
  return query select v_id, false, 'quarentena'::text;
end;
$$;

-- 'erro' agenda nova tentativa em min(2^tentativas, 60) minutos.
create function interno.marcar_entrada_webhook(p_id uuid, p_estado text, p_erro text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_estado is null or p_estado not in ('processando', 'processada', 'erro', 'ignorada') then
    perform interno.falhar('estado_invalido', coalesce(p_estado, 'null'));
  end if;
  update public.entrada_webhook e
     set estado = p_estado,
         tentativas = e.tentativas + case when p_estado = 'erro' then 1 else 0 end,
         proxima_tentativa_em = case when p_estado = 'erro'
           then pg_catalog.now() + pg_catalog.make_interval(mins => least(power(2, e.tentativas)::int, 60))
           else null end,
         erro = case when p_estado = 'erro' then pg_catalog.left(p_erro, 200) else null end,
         processada_em = case when p_estado in ('processada', 'ignorada') then pg_catalog.now() else e.processada_em end
   where e.id = p_id and e.estado <> 'quarentena';
end;
$$;

create function interno.entradas_para_reprocessar(p_limite int)
returns setof public.entrada_webhook
language sql
security definer
set search_path = ''
as $$
  select e.* from public.entrada_webhook e
   where (e.estado = 'recebida' and e.recebida_em < pg_catalog.now() - interval '2 minutes')
      or (e.estado = 'erro' and e.proxima_tentativa_em <= pg_catalog.now())
   order by e.recebida_em
   limit greatest(coalesce(p_limite, 0), 0)
   for update skip locked;
$$;

create function interno.ler_entrada_webhook(p_id uuid)
returns setof public.entrada_webhook
language sql
stable
security definer
set search_path = ''
as $$
  select e.* from public.entrada_webhook e where e.id = p_id;
$$;

revoke execute on function interno.registrar_entrada_webhook(text, text, text, text, bytea, text, text, jsonb),
  interno.marcar_entrada_webhook(uuid, text, text),
  interno.entradas_para_reprocessar(int),
  interno.ler_entrada_webhook(uuid)
  from public, anon, authenticated;
grant execute on function interno.registrar_entrada_webhook(text, text, text, text, bytea, text, text, jsonb),
  interno.marcar_entrada_webhook(uuid, text, text),
  interno.entradas_para_reprocessar(int),
  interno.ler_entrada_webhook(uuid)
  to service_role;
