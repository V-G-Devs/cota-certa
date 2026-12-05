-- PGX-222: nenhuma função interno.* executável por anon/authenticated.
-- A F02 concedia EXECUTE em interno.tem_papel para as policies de RLS.
-- Mover preserva OID, corpo, owner e dependências das policies (inclusive Storage).
-- Novas policies devem chamar public.tem_papel, nunca o wrapper interno.
alter function interno.tem_papel(uuid, text[]) set schema public;
comment on function public.tem_papel(uuid, text[]) is 'rpc:autenticado';
revoke execute on function public.tem_papel(uuid, text[]) from public, anon;
grant execute on function public.tem_papel(uuid, text[]) to authenticated;

-- Compatibilidade para RPCs SECURITY DEFINER que chamam pelo nome antigo.
create function interno.tem_papel(p_bolao_id uuid, p_papeis text[])
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.tem_papel(p_bolao_id, p_papeis);
$$;
revoke execute on function interno.tem_papel(uuid, text[]) from public, anon, authenticated;
