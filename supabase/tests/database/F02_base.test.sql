-- F02.1: base do banco, esquema interno, papel cota_equipe e convenção de erros (unitário).
begin;
select plan(16);
select has_extension('extensions', 'pgcrypto', 'pgcrypto no esquema extensions');
select has_schema('interno');
select has_function('interno', 'falhar', array['text','text']);
select throws_ok($$ select interno.falhar('sem_permissao') $$, 'P0001', 'sem_permissao');
select throws_ok($$ select interno.falhar('config_invalida', 'regra x') $$, 'P0001', 'config_invalida', 'código com detalhe');
-- o detalhe chega ao cliente no campo detail
create function pg_temp.detalhe_de_falhar() returns text language plpgsql as $f$
declare v text;
begin
  perform interno.falhar('config_invalida', 'regra x');
  return null;
exception when sqlstate 'P0001' then
  get stacked diagnostics v = pg_exception_detail;
  return v;
end $f$;
select is(pg_temp.detalhe_de_falhar(), 'regra x', 'detail = p_detalhe');
select ok(not has_schema_privilege('authenticated', 'interno', 'USAGE'), 'authenticated sem acesso a interno');
select ok(not has_schema_privilege('anon', 'interno', 'USAGE'), 'anon sem acesso a interno');
select ok(exists(select 1 from pg_roles where rolname = 'cota_equipe' and not rolcanlogin), 'papel cota_equipe nologin');
select ok(has_schema_privilege('cota_equipe', 'interno', 'USAGE'), 'equipe enxerga interno pelo SQL');
select ok(has_schema_privilege('service_role', 'interno', 'USAGE'), 'service_role enxerga interno');
-- privilégios padrão: objetos novos nascem fechados ao cliente (desfeitos no rollback)
create function public.f02_tmp_fn() returns int language sql as 'select 1';
create function interno.f02_tmp_fn() returns int language sql as 'select 1';
create table public.f02_tmp_tab (id int);
select ok(not has_function_privilege('anon', 'public.f02_tmp_fn()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.f02_tmp_fn()', 'EXECUTE'), 'função nova de public sem EXECUTE para o cliente');
select ok(not has_function_privilege('anon', 'interno.f02_tmp_fn()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'interno.f02_tmp_fn()', 'EXECUTE'), 'função nova de interno sem EXECUTE para o cliente');
select ok(not has_table_privilege('anon', 'public.f02_tmp_tab', 'INSERT,UPDATE,DELETE')
  and not has_table_privilege('authenticated', 'public.f02_tmp_tab', 'INSERT,UPDATE,DELETE'), 'tabela nova de public sem escrita para o cliente');
select ok(not has_table_privilege('anon', 'public.f02_tmp_tab', 'SELECT')
  and not has_table_privilege('authenticated', 'public.f02_tmp_tab', 'SELECT'), 'revisão final: tabela nova de public sem SELECT para o cliente');
create view public.f02_tmp_view as select 1 as x;
select ok(not has_table_privilege('anon', 'public.f02_tmp_view', 'SELECT')
  and not has_table_privilege('authenticated', 'public.f02_tmp_view', 'SELECT'), 'revisão final: view nova de public sem SELECT para o cliente');
select * from finish();
rollback;
