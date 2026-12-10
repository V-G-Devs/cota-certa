-- PGX-477: no Supabase hospedado o postgres nao pode definir app.url_publica
-- (42501 em alter database), entao o ensaio caia em cotacerta.app nos links da
-- cobranca. A URL publica passa a vir do Vault, como url_funcoes.
create or replace function interno.url_publica()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select nullif(s.decrypted_secret, '')
       from vault.decrypted_secrets s
      where s.name = 'url_publica'
      limit 1),
    'https://cotacerta.app');
$$;

revoke execute on function interno.url_publica() from public, anon, authenticated;
grant execute on function interno.url_publica() to service_role;
