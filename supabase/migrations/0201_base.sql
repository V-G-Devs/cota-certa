-- F02.1: base do banco — esquema interno, papel da equipe, privilégios padrão fechados e
-- convenção única de erros (P0001 + código snake_case na mensagem).

create extension if not exists pgcrypto with schema extensions;

-- Esquema dos helpers: fora do PostgREST e sem USAGE para o cliente.
create schema if not exists interno;
revoke all on schema interno from public, anon, authenticated;

-- Papel de banco da equipe (reconciliação, item 7): cada login da equipe é membro dele.
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'cota_equipe') then
    create role cota_equipe nologin;
  end if;
end $$;

grant usage on schema interno to cota_equipe, service_role;

-- Funções novas nascem sem EXECUTE para o cliente; tabelas novas sem escrita para o cliente.
-- O EXECUTE para PUBLIC é um padrão embutido do Postgres e só sai pela forma global (sem
-- `in schema`): privilégios padrão por esquema só acrescentam aos globais.
alter default privileges revoke execute on functions from public;
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;
alter default privileges in schema interno revoke execute on functions from public, anon, authenticated;
-- Tabelas e views novas nascem sem NENHUM privilégio para o cliente (nem SELECT: o padrão do Supabase
-- daria SELECT a anon/authenticated, e uma view do dono ignora RLS e privilégio de coluna). Cada
-- migração concede explicitamente o que o cliente pode ler.
alter default privileges in schema public revoke all on tables from public, anon, authenticated;

-- Única forma de sinalizar erro de negócio: o app traduz `message` em app/lib/nucleo/erros.dart.
create function interno.falhar(p_codigo text, p_detalhe text default null)
returns void
language plpgsql
volatile
set search_path = ''
as $$
begin
  raise exception using errcode = 'P0001', message = p_codigo, detail = coalesce(p_detalhe, '');
end;
$$;

revoke execute on function interno.falhar(text, text) from public, anon, authenticated;
