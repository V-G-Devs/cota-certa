create table public.dispositivo_push (
  id uuid primary key default gen_random_uuid(),
  perfil_id uuid not null references public.perfil(id) on delete cascade,
  endpoint_hash bytea not null unique,
  assinatura_cifrada bytea not null,
  tipo text not null default 'web_push' check (tipo = 'web_push'),
  user_agent text,
  ativo boolean not null default true,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now(),
  desativado_em timestamptz
);
alter table public.dispositivo_push enable row level security;
revoke all on public.dispositivo_push from public, anon, authenticated, service_role;
create index dispositivo_push_perfil_idx on public.dispositivo_push (perfil_id) where ativo;

alter table public.notificacao add column lote_push_id uuid;

create function public.registrar_dispositivo(p_assinatura jsonb, p_user_agent text default null)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_endpoint text := p_assinatura ->> 'endpoint';
  v_id uuid;
begin
  if coalesce(v_endpoint, '') !~ '^https://[^[:space:]]+$'
    or pg_catalog.length(v_endpoint) > 4096
    or pg_catalog.jsonb_typeof(p_assinatura #> '{keys,p256dh}') is distinct from 'string'
    or pg_catalog.jsonb_typeof(p_assinatura #> '{keys,auth}') is distinct from 'string'
    or pg_catalog.btrim(p_assinatura #>> '{keys,p256dh}') = ''
    or pg_catalog.btrim(p_assinatura #>> '{keys,auth}') = ''
    or pg_catalog.pg_column_size(p_assinatura) > 8192 then
    perform interno.falhar('assinatura_invalida');
  end if;

  insert into public.dispositivo_push (perfil_id, endpoint_hash, assinatura_cifrada, user_agent)
  values (v_perfil, extensions.digest(v_endpoint, 'sha256'),
    interno.cifrar_com('cifra_dispositivo', p_assinatura::text), pg_catalog.left(p_user_agent, 512))
  on conflict (endpoint_hash) do update set
    perfil_id = excluded.perfil_id, assinatura_cifrada = excluded.assinatura_cifrada,
    user_agent = excluded.user_agent, ativo = true, atualizado_em = now(), desativado_em = null
  returning id into v_id;
  return v_id;
end;
$$;

create function public.remover_dispositivo(p_endpoint text)
returns void
language sql security definer set search_path = ''
as $$
  update public.dispositivo_push
     set ativo = false, atualizado_em = now(), desativado_em = now()
   where perfil_id = interno.perfil_atual() and ativo
     and endpoint_hash = extensions.digest(p_endpoint, 'sha256');
$$;

create function interno.lote_push_pendente(p_limite int default 100)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_aviso record;
  v_dispositivos jsonb;
  v_lote jsonb := '[]'::jsonb;
  v_lote_id uuid := gen_random_uuid();
begin
  for v_aviso in
    select n.id, n.destinatario_id, n.titulo, n.corpo, n.link
      from public.notificacao n
      join public.modelo_aviso m on m.tipo = n.tipo and m.envia_push
     where n.estado in ('pendente', 'enviando') and n.data_alvo <= now()
       and n.proxima_tentativa_em <= now()
     order by n.proxima_tentativa_em, n.id
     limit greatest(0, least(100, coalesce(p_limite, 100)))
     for update of n skip locked
  loop
    with assinaturas as materialized (
      select d.id, interno.decifrar_com('cifra_dispositivo', d.assinatura_cifrada)::jsonb a
        from public.dispositivo_push d where d.perfil_id = v_aviso.destinatario_id and d.ativo
    )
    select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'dispositivo_id', id, 'endpoint', a ->> 'endpoint',
      'p256dh', a #>> '{keys,p256dh}', 'auth', a #>> '{keys,auth}'
    ) order by id) into v_dispositivos from assinaturas;

    if v_dispositivos is null then
      update public.notificacao set estado = 'sem_dispositivo', lote_push_id = null where id = v_aviso.id;
    else
      -- Um lote abandonado fica elegível automaticamente após cinco minutos.
      update public.notificacao
         set estado = 'enviando', proxima_tentativa_em = now() + interval '5 minutes', lote_push_id = v_lote_id
       where id = v_aviso.id;
      v_lote := v_lote || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
        'notificacao_id', v_aviso.id, 'lote_id', v_lote_id, 'titulo', v_aviso.titulo,
        'corpo', v_aviso.corpo, 'link', v_aviso.link, 'dispositivos', v_dispositivos
      ));
    end if;
  end loop;
  return v_lote;
end;
$$;

create function interno.registrar_resultado_push(p_resultados jsonb)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_resultado record;
begin
  for v_resultado in
    with resultados as materialized (
      select * from pg_catalog.jsonb_to_recordset(p_resultados)
        as r(notificacao_id uuid, dispositivo_id uuid, lote_id uuid, status text)
       where status in ('ok', 'expirado', 'erro')
    ), avisos as materialized (
      select n.id, n.destinatario_id, n.tentativas, n.lote_push_id
        from public.notificacao n
       where n.estado = 'enviando' and exists (
         select from resultados r where r.notificacao_id = n.id and (r.lote_id is null or r.lote_id = n.lote_push_id)
       )
       order by n.id
       for update of n
    )
    select n.id, n.destinatario_id, n.tentativas, bool_or(r.status = 'ok') as sucesso,
           bool_or(r.status = 'erro') as erro,
           array_agg(d.id order by d.id) filter (where r.status = 'expirado') as expirados
      from avisos n
      join resultados r on r.notificacao_id = n.id and (r.lote_id is null or r.lote_id = n.lote_push_id)
      join public.dispositivo_push d on d.id = r.dispositivo_id and d.perfil_id = n.destinatario_id
     group by n.id, n.destinatario_id, n.tentativas
     order by n.id
  loop
    update public.dispositivo_push
       set ativo = false, atualizado_em = now(), desativado_em = now()
     where perfil_id = v_resultado.destinatario_id and ativo and id = any(v_resultado.expirados);

    update public.notificacao
       set estado = case
             when v_resultado.sucesso then 'enviada'
             when not v_resultado.erro then 'sem_dispositivo'
             when v_resultado.tentativas >= 4 then 'falhou'
             else 'pendente'
           end,
           enviada_em = case when v_resultado.sucesso then now() end,
           tentativas = tentativas + case when v_resultado.erro and not v_resultado.sucesso then 1 else 0 end,
           proxima_tentativa_em = now() + coalesce(
             (array[interval '1 minute', interval '5 minutes', interval '15 minutes', interval '60 minutes'])[v_resultado.tentativas + 1],
             interval '0'),
           lote_push_id = null
     where id = v_resultado.id;
  end loop;
end;
$$;

comment on function public.registrar_dispositivo(jsonb, text) is 'rpc:autenticado';
comment on function public.remover_dispositivo(text) is 'rpc:autenticado';
revoke all on function public.registrar_dispositivo(jsonb, text), public.remover_dispositivo(text),
  interno.lote_push_pendente(int), interno.registrar_resultado_push(jsonb)
  from public, anon, authenticated, service_role;
grant execute on function public.registrar_dispositivo(jsonb, text), public.remover_dispositivo(text) to authenticated;
grant execute on function interno.lote_push_pendente(int), interno.registrar_resultado_push(jsonb) to service_role;
