-- F03.3 (integração): papéis reais, RLS e grants de documentos e aceites.
begin;
\ir _apoio/F03_cenarios.psql
select plan(12);
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
select testes.aceitar_documentos(:'carlos');
-- anon: só pela RPC (a varredura F02 mantém anon lendo só config_loteria e concurso)
select testes.entrar_anonimo();
select throws_ok($$ select id from public.documento_legal $$, '42501', null, 'anon não lê a tabela direto');
select is((select count(*) from public.ler_documentos_vigentes())::int, 2, 'anon lê pela RPC');
select throws_ok($$ select public.registrar_aceites_conta('{"termos_uso":1,"politica_privacidade":1}', true) $$, '42501', null, 'anon não registra aceite');
select testes.sair();
-- authenticated: vê só os próprios aceites; não escreve direto
select testes.entrar_como(:'bruno');
select is((select count(*) from public.aceite_conta)::int, 0, 'Bruno não vê aceites de Carlos');
select is((select count(*) from public.documento_legal)::int, 2, 'autenticado lê os documentos publicados');
select throws_ok($$ insert into public.aceite_conta (perfil_id, documento_id, declarou_18, origem, hash_documento)
  select (select id from public.perfil limit 1), id, true, 'web', hash from public.documento_legal limit 1 $$, '42501', null, 'cliente não grava aceite direto');
select throws_ok($$ select interno.conta_apta(gen_random_uuid()) $$, '42501', null, 'conta_apta fechada ao cliente');
select throws_ok($$ select interno.exigir_conta_apta(gen_random_uuid()) $$, '42501', null, 'exigir_conta_apta fechada ao cliente');
select lives_ok($$ select public.registrar_aceites_conta('{"termos_uso":1,"politica_privacidade":1}', true) $$, 'Bruno aceita');
select is((select count(*) from public.aceite_conta)::int, 2, 'Bruno vê os próprios aceites');
select testes.entrar_como(:'carlos');
select is((select count(*) from public.aceite_conta)::int, 2, 'Carlos vê só os dele');
select testes.sair();
-- conta em exclusão não aceita
update public.perfil set status = 'exclusao_solicitada' where id = :'bruno';
select testes.entrar_como(:'bruno');
select throws_ok($$ select public.registrar_aceites_conta('{"termos_uso":1,"politica_privacidade":1}', true) $$, 'P0001', 'conta_em_exclusao');
select testes.sair();
select * from finish();
rollback;
