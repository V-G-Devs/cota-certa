-- F15.1 (integração): auditoria da equipe e RPCs da equipe chamadas pelos papéis reais
-- (authenticated com claims, anon, service_role, cota_equipe por SET ROLE). O login próprio de verdade
-- (session_user = eq_*) está em supabase/tests/sessao/F15_equipe_login.sh.
begin;
\ir _apoio/F15_cenarios.psql
select plan(19);
select interno.conceder_papel_equipe(:'gava', array['auditoria','triagem'], 'eq_gava', 'bootstrap');

-- authenticated (até um membro da equipe logado no app) não alcança a trilha nem as funções
select testes.entrar_como(:'gava');
select throws_ok($$ select seq from public.auditoria_equipe $$, '42501', null, 'authenticated não lê auditoria_equipe');
select throws_ok($$ insert into public.auditoria_equipe (seq) values (999) $$, '42501', null, 'authenticated não escreve auditoria_equipe');
select throws_ok($$ select public.operador_sql('triagem') $$, '42501', null, 'authenticated não chama operador_sql');
select throws_ok(format($$ select interno.conceder_papel_equipe(%L, array['suporte'], null, 'x') $$, :'zeca'), '42501', null, 'authenticated não concede papel');
select throws_ok(format($$ select interno.revogar_papel_equipe(%L, 'triagem', 'x') $$, :'gava'), '42501', null, 'authenticated não revoga papel');
select throws_ok($$ select interno.registrar_auditoria_equipe(null, 'x', 'y', 'z', null, null, 'ok') $$, '42501', null, 'authenticated não grava auditoria');
-- anon
select testes.entrar_anonimo();
select throws_ok($$ select seq from public.auditoria_equipe $$, '42501', null, 'anon não lê auditoria_equipe');
select throws_ok($$ select public.operador_sql('triagem') $$, '42501', null, 'anon não chama operador_sql');
-- service_role (Edge do painel): passa p_operador_id, mas não concede papel nem escreve a trilha direto
select testes.entrar_servico();
select lives_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'triagem') $$, :'gava'), 'Edge confere o papel do operador');
select throws_ok($$ select seq from public.auditoria_equipe $$, '42501', null, 'service_role não lê auditoria_equipe direto');
select throws_ok($$ insert into public.auditoria_equipe (seq) values (999) $$, '42501', null, 'service_role não escreve auditoria_equipe');
select throws_ok(format($$ select interno.conceder_papel_equipe(%L, array['suporte'], null, 'x') $$, :'zeca'), '42501', null, 'service_role não concede papel');
select throws_ok($$ select interno.registrar_auditoria_equipe(null, 'x', 'y', 'z', null, null, 'ok') $$, '42501', null, 'service_role não grava auditoria');
select throws_ok(format($$ select interno.exigir_sem_conflito(%L, %L) $$, :'gava', :'b'), '42501', null, 'service_role não chama exigir_sem_conflito direto');
select testes.sair();
-- cota_equipe por SET ROLE na sessão postgres: tem EXECUTE, mas não vira operador (vale o session_user)
grant cota_equipe to postgres with inherit false, set true;
grant usage on schema extensions to cota_equipe;   -- só para o pgTAP rodar sob o papel (desfeito no rollback)
set local role cota_equipe;
select throws_ok($$ select public.operador_sql('triagem') $$, 'P0001', 'sem_permissao', 'cota_equipe sem login próprio não é operador');
select throws_ok(format($$ select interno.conceder_papel_equipe(%L, array['suporte'], null, 'x') $$, :'zeca'), 'P0001', 'sem_permissao', 'cota_equipe sem login próprio não concede');
select throws_ok($$ select seq from public.auditoria_equipe $$, '42501', null, 'cota_equipe não lê auditoria_equipe direto');
select throws_ok($$ select interno.registrar_auditoria_equipe(null, 'x', 'y', 'z', null, null, 'ok') $$, '42501', null, 'cota_equipe não grava auditoria direto');
reset role;
-- a trilha da equipe não entra na cadeia pública do bolão
select is((select count(*) from public.evento_auditoria where tipo like 'papel_equipe%')::int, 0, 'concessão fora da cadeia pública do bolão');
select * from finish();
rollback;
