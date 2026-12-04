create function interno.disparar_envio_push()
returns bigint
language plpgsql security definer set search_path = ''
as $$
declare
  v_url text;
  v_token text;
begin
  if not exists (
    select from public.notificacao n join public.modelo_aviso m on m.tipo = n.tipo
     where m.envia_push and n.estado in ('pendente', 'enviando')
       and n.data_alvo <= now() and n.proxima_tentativa_em <= now()
  ) then
    return null;
  end if;
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'url_funcoes';
  select decrypted_secret into v_token from vault.decrypted_secrets where name = 'token_tarefas';
  if nullif(v_url, '') is null or nullif(v_token, '') is null then
    return null;
  end if;
  return net.http_post(
    url := pg_catalog.rtrim(v_url, '/') || '/enviar_push_pendente',
    headers := pg_catalog.jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || v_token),
    body := '{}'::jsonb,
    timeout_milliseconds := 60000
  );
end;
$$;

revoke all on function interno.disparar_envio_push() from public, anon, authenticated, service_role;
grant execute on function interno.disparar_envio_push() to service_role;
select cron.schedule('entregar-avisos', '* * * * *', $$select interno.disparar_envio_push()$$);
