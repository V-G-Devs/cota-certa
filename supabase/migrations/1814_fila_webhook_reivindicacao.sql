-- PGX-403 (S8): a trava SQL acaba antes da chamada ao provedor. A reivindicação persiste
-- por cinco minutos para impedir que outra rodada pegue a mesma entrada nesse intervalo.
alter table public.entrada_webhook
  add column reivindicada_em timestamptz,
  add column reivindicacao uuid;

create or replace function interno.entradas_para_reprocessar(p_limite int)
returns setof public.entrada_webhook
language sql
security definer
set search_path = ''
as $$
  with reivindicadas as (
    update public.entrada_webhook e
       set estado = 'processando', reivindicada_em = pg_catalog.now(), reivindicacao = pg_catalog.gen_random_uuid()
     where e.id in (
       select f.id from public.entrada_webhook f
        where (f.estado = 'recebida' and f.recebida_em < pg_catalog.now() - interval '2 minutes')
           or (f.estado = 'erro' and f.proxima_tentativa_em <= pg_catalog.now())
           -- Entradas antigas em processamento ainda não têm data de reivindicação.
           or (f.estado = 'processando' and coalesce(f.reivindicada_em, f.recebida_em)
               <= pg_catalog.now() - interval '5 minutes')
        order by f.recebida_em, f.id
        limit greatest(coalesce(p_limite, 0), 0)
        for update skip locked
     )
     returning e.*
  )
  select r.* from reivindicadas r order by r.recebida_em, r.id;
$$;

create or replace function interno.marcar_entrada_webhook(p_id uuid, p_estado text, p_erro text, p_reivindicacao uuid)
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
           then pg_catalog.now() + pg_catalog.make_interval(mins => least(power(2, least(e.tentativas, 6))::int, 60))
           else null end,
         erro = case when p_estado = 'erro' then pg_catalog.left(p_erro, 200) else null end,
         processada_em = case when p_estado in ('processada', 'ignorada') then pg_catalog.now() else e.processada_em end,
         reivindicada_em = case when p_estado = 'processando' then e.reivindicada_em end,
         reivindicacao = case when p_estado = 'processando' then e.reivindicacao end
   where e.id = p_id and e.estado not in ('quarentena', 'processada', 'ignorada')
     and e.reivindicacao is not distinct from p_reivindicacao;
end;
$$;

-- Preserva a chamada do webhook após o 200. O token nulo só altera uma entrada sem reivindicação.
create or replace function interno.marcar_entrada_webhook(p_id uuid, p_estado text, p_erro text)
returns void
language sql
security definer
set search_path = ''
as $$
  select interno.marcar_entrada_webhook(p_id, p_estado, p_erro, null::uuid);
$$;

revoke execute on function interno.marcar_entrada_webhook(uuid, text, text, uuid) from public, anon, authenticated;
grant execute on function interno.marcar_entrada_webhook(uuid, text, text, uuid) to service_role;

-- Uma reivindicação vencida precisa acordar o cron mesmo sem cobrança ou outro trabalho pendente.
create or replace function interno.disparar_reconciliacao()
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
                         or (e.estado = 'erro' and e.proxima_tentativa_em <= pg_catalog.now())
                         or (e.estado = 'processando' and coalesce(e.reivindicada_em, e.recebida_em)
                             <= pg_catalog.now() - interval '5 minutes'))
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
