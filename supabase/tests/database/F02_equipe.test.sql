-- F02.7: equipe_papel, eh_equipe, exigir_papel_equipe e gancho de suspensão (unitário). Review Focus 6.
-- O caminho SQL com login próprio (session_user = login da equipe) está em
-- supabase/tests/sessao/equipe_login.sh: no Supabase o `postgres` não é superusuário e não pode
-- `set session authorization` (Ruling F02.7).
begin;
select plan(26);
\ir _apoio/F02_cenarios.psql
-- tabela fechada ao cliente
select ok((select relrowsecurity from pg_class where oid = 'public.equipe_papel'::regclass), 'equipe_papel com RLS');
select is((select count(*) from pg_policies where schemaname = 'public' and tablename = 'equipe_papel')::int, 0, 'sem política: fechada ao cliente');
select ok(not has_table_privilege('authenticated', 'public.equipe_papel', 'SELECT') and not has_table_privilege('anon', 'public.equipe_papel', 'SELECT'), 'cliente não lê equipe_papel');
select ok(not has_table_privilege('authenticated', 'public.equipe_papel', 'INSERT,UPDATE,DELETE') and not has_table_privilege('anon', 'public.equipe_papel', 'INSERT,UPDATE,DELETE'), 'cliente não escreve equipe_papel');
select is((select count(*) from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'equipe_papel')::int, 0, 'fora do Realtime');
-- arrange: login de teste da equipe (desfeito no rollback)
create role eq_teste_f02 login in role cota_equipe;
insert into public.equipe_papel (perfil_id, papel, db_role, motivo) values (:'estranho', 'resultado', 'eq_teste_f02', 'teste');
select throws_ok(format($$ insert into public.equipe_papel (perfil_id, papel) values (%L, 'dono') $$, :'estranho'), '23514', null, 'papel de equipe fora da lista');
select throws_ok(format($$ insert into public.equipe_papel (perfil_id, papel, db_role) values (%L, 'triagem', 'eq_teste_f02') $$, :'ana'), '23P01', null, 'um login de banco, um perfil');
select lives_ok(format($$ insert into public.equipe_papel (perfil_id, papel, db_role) values (%L, 'triagem', 'eq_teste_f02') $$, :'estranho'), 'mesmo login, mesmo perfil, outro papel');
select throws_ok(format($$ insert into public.equipe_papel (perfil_id, papel) values (%L, 'resultado') $$, :'estranho'), '23505', null, 'papel ativo duplicado');
select throws_ok(format($$ insert into public.equipe_papel (perfil_id, papel, ativo) values (%L, 'suporte', false) $$, :'estranho'), '23514', null, 'inativo exige revogado_em');
-- caminho do painel (operador vindo do JWT pela Edge)
select lives_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'resultado') $$, :'estranho'));
select throws_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'suporte') $$, :'estranho'), 'P0001', 'sem_permissao', 'sem o papel pedido');
select throws_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'resultado') $$, :'carlos'), 'P0001', 'sem_permissao', 'organizador não é equipe');
select throws_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'dono') $$, :'estranho'), 'P0001', 'papel_invalido');
-- caminho SQL na sessão do teste (session_user = postgres)
select is(interno.eh_equipe(), false, 'postgres não é equipe');
select throws_ok($$ select interno.exigir_papel_equipe('resultado') $$, 'P0001', 'sem_permissao', 'sessão sem login de equipe');
select throws_ok($$ select interno.exigir_papel_equipe('dono') $$, 'P0001', 'papel_invalido', 'papel fora da lista pelo SQL');
-- Review Focus 6: current_user = login da equipe não basta; vale o session_user
grant eq_teste_f02 to postgres with inherit false, set true;
set local role eq_teste_f02;
select interno.eh_equipe() as eh_set_role \gset
reset role;
select is(:'eh_set_role'::boolean, false, 'Review Focus 6: SET ROLE para o login da equipe não vira equipe (usa session_user)');
-- revogação
update public.equipe_papel set ativo = false, revogado_em = now() where perfil_id = :'estranho' and papel = 'resultado';
select throws_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'resultado') $$, :'estranho'), 'P0001', 'sem_permissao', 'papel revogado não vale');
select lives_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'triagem') $$, :'estranho'), 'outro papel vigente continua valendo');
-- gancho de suspensão (corpo vazio até a F15)
select has_function('interno', 'exigir_sem_suspensao', array['uuid','uuid']);
select lives_ok(format($$ select interno.exigir_sem_suspensao(%L, %L) $$, :'carlos', :'b'), 'gancho não lança');
select lives_ok(format($$ select interno.exigir_sem_suspensao(%L, null) $$, :'carlos'), 'gancho aceita bolão nulo (criar)');
-- nada disso é executável pelo cliente
select ok(not has_function_privilege('authenticated', 'interno.exigir_sem_suspensao(uuid,uuid)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'interno.exigir_papel_equipe(uuid,text)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'interno.exigir_papel_equipe(text)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'interno.eh_equipe()', 'EXECUTE')
  and not has_function_privilege('anon', 'interno.eh_equipe()', 'EXECUTE'), 'equipe e suspensão fechadas ao cliente');
select ok(has_function_privilege('cota_equipe', 'interno.eh_equipe()', 'EXECUTE')
  and has_function_privilege('cota_equipe', 'interno.exigir_papel_equipe(text)', 'EXECUTE')
  and not has_function_privilege('cota_equipe', 'interno.exigir_papel_equipe(uuid,text)', 'EXECUTE'), 'equipe executa o caminho SQL, não o do painel');
select ok(has_function_privilege('service_role', 'interno.exigir_papel_equipe(uuid,text)', 'EXECUTE')
  and not has_function_privilege('service_role', 'interno.exigir_papel_equipe(text)', 'EXECUTE'), 'service_role executa só o caminho do painel');
select * from finish();
rollback;
