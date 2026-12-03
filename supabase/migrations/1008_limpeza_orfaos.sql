-- F10 (revisão): limpeza de uploads órfãos. A URL assinada de envio (autorizar_upload) cria o
-- objeto antes de existir linha em `arquivo`; se a pessoa nunca publica, ou a publicação cai no
-- meio, o objeto fica solto. De hora em hora o pg_cron chama a Edge `limpar_orfaos`, que apaga
-- pela API do Storage o que `interno.uploads_orfaos` listar (apagar só a linha deixaria o arquivo).

create function interno.uploads_orfaos(p_idade interval, p_limite int)
returns table (bucket text, caminho text, criado_em timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select o.bucket_id::text, o.name::text, o.created_at
    from storage.objects o
   where o.bucket_id in ('bilhetes-originais', 'bilhetes-publicos')
     and o.created_at < interno.agora() - p_idade
     and not exists (
       select 1 from public.arquivo a
        where a.bucket = o.bucket_id and a.storage_key = o.name
     )
   order by o.created_at, o.name
   limit greatest(p_limite, 0);
$$;

create function interno.disparar_limpeza_orfaos()
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text;
  v_token text;
begin
  -- Mesmo prazo da Edge: só chama quando há o que apagar.
  if not exists (select 1 from interno.uploads_orfaos(interval '24 hours', 1)) then
    return null;
  end if;

  select s.decrypted_secret into v_url
    from vault.decrypted_secrets s
   where s.name = 'url_funcoes'
   limit 1;

  select s.decrypted_secret into v_token
    from vault.decrypted_secrets s
   where s.name = 'token_servico'
   limit 1;

  if v_url is null or v_url = '' or v_token is null or v_token = '' then
    return null;
  end if;

  return net.http_post(
    url := pg_catalog.rtrim(v_url, '/') || '/limpar_orfaos',
    body := '{}'::jsonb,
    headers := pg_catalog.jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || v_token
    )
  );
end;
$$;

revoke execute on function
  interno.uploads_orfaos(interval, int),
  interno.disparar_limpeza_orfaos()
  from public, anon, authenticated;

grant execute on function
  interno.uploads_orfaos(interval, int),
  interno.disparar_limpeza_orfaos()
  to service_role;

select cron.schedule('limpar_orfaos', '17 * * * *', 'select interno.disparar_limpeza_orfaos()');
