-- F02.7 (integração): travas, papéis e equipe chamados pelos papéis reais.
begin;
select plan(17);
\ir _apoio/F02_cenarios.psql
select testes.dar_papel(:'b', :'ana', 'coorganizador');
select testes.dar_papel(:'b', :'bruno', 'participante');
create role eq_integ_f02 login in role cota_equipe;
insert into public.equipe_papel (perfil_id, papel, db_role) values (:'estranho', 'suporte', 'eq_integ_f02');
-- authenticated não alcança helpers
select testes.entrar_como(:'carlos');
select throws_ok(format($$ select public.travar_bolao(%L) $$, :'b'), '42501', null, 'authenticated não chama travar_bolao');
select throws_ok(format($$ select public.exigir_papel(%L, array['organizador']) $$, :'b'), '42501', null, 'authenticated não chama exigir_papel');
select throws_ok($$ select interno.eh_equipe() $$, '42501', null, 'authenticated não chama eh_equipe');
select throws_ok($$ select id from public.equipe_papel $$, '42501', null, 'authenticated não lê equipe_papel');
-- RLS com interno.tem_papel: organizador vê todos os papéis; co-organizador e participante só os próprios
select is((select count(*) from public.bolao_papel where bolao_id = :'b')::int, 3, 'organizador vê os 3 papéis');
select testes.entrar_como(:'ana');
select is((select array_agg(papel) from public.bolao_papel), array['coorganizador'], 'co-organizador vê só o próprio papel');
select is((select count(*) from public.bolao where id = :'b')::int, 1, 'co-organizador vê o bolão');
select testes.entrar_como(:'bruno');
select is((select array_agg(papel) from public.bolao_papel), array['participante'], 'participante vê só o próprio papel');
-- anon
select testes.entrar_anonimo();
select throws_ok($$ select id from public.equipe_papel $$, '42501', null, 'anon não lê equipe_papel');
select throws_ok(format($$ select public.travar_bolao(%L) $$, :'b'), '42501', null, 'anon não chama travar_bolao');
-- service_role (Edge do painel): caminho com p_operador_id
select testes.entrar_servico();
select lives_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'suporte') $$, :'estranho'), 'Edge confere o papel do operador');
select throws_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'configuracao') $$, :'estranho'), 'P0001', 'sem_permissao', 'Edge: papel que o operador não tem');
select throws_ok($$ select interno.exigir_papel_equipe('suporte') $$, '42501', null, 'service_role não usa o caminho SQL');
select throws_ok(format($$ insert into public.equipe_papel (perfil_id, papel) values (%L, 'configuracao') $$, :'carlos'), '42501', null, 'revisão final: service_role não concede papel de equipe');
select throws_ok(format($$ update public.equipe_papel set db_role = 'outro' where perfil_id = %L $$, :'estranho'), '42501', null, 'revisão final: service_role não altera equipe_papel');
select throws_ok($$ delete from public.equipe_papel $$, '42501', null, 'revisão final: service_role não apaga equipe_papel');
select testes.sair();
-- cota_equipe sem login próprio (SET ROLE na sessão postgres) não ganha nada
grant cota_equipe to postgres with inherit false, set true;
set local role cota_equipe;
select interno.eh_equipe() as eh \gset
reset role;
select is(:'eh'::boolean, false, 'SET ROLE cota_equipe sem login próprio não é equipe');
select * from finish();
rollback;
