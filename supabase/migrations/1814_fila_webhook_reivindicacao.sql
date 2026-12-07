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
