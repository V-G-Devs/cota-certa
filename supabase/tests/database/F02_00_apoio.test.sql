-- Apoio comum dos testes de banco (reconciliação, item 13). Sem begin/rollback: o esquema `testes`
-- persiste entre os arquivos de teste (roda antes deles por ordem alfabética). Idempotente.
-- Não vai para produção: só existe no banco onde `supabase test db` roda.
create extension if not exists pgtap with schema extensions;
create schema if not exists testes;
grant usage on schema testes to anon, authenticated, service_role;
-- funções acrescentadas nas tarefas F02.3, F02.4 e F02.6; cenários em _apoio/F02_cenarios.psql (F02.6)

select plan(1);
select has_schema('testes');
select * from finish();
