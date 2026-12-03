-- F03.3: documentos legais versionados, aceite, declaração 18+ e conta apta (unitário).
begin;
\ir _apoio/F03_cenarios.psql
select plan(14);
select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
select is(interno.conta_apta(:'bruno'), false, 'sem aceite não está apta');
select testes.entrar_anonimo();
select is((select count(*) from public.ler_documentos_vigentes() where not aceito)::int, 2, 'visitante lê os dois documentos');
select testes.entrar_como(:'bruno');
select throws_ok($$ select public.registrar_aceites_conta('{"termos_uso":1,"politica_privacidade":1}', false) $$, 'P0001', 'maioridade_nao_declarada');
select throws_ok($$ select public.registrar_aceites_conta('{"termos_uso":1}', true) $$, 'P0001', 'aceite_incompleto');
select throws_ok($$ select public.registrar_aceites_conta('{"termos_uso":0,"politica_privacidade":1}', true) $$, 'P0001', 'versao_desatualizada');
select lives_ok($$ select public.registrar_aceites_conta('{"termos_uso":1,"politica_privacidade":1}', true) $$);
select lives_ok($$ select public.registrar_aceites_conta('{"termos_uso":1,"politica_privacidade":1}', true) $$, 'repetir é idempotente');
select testes.sair();
select is(interno.conta_apta(:'bruno'), true, 'aceite com 18+ deixa apta');
select lives_ok(format($$ select interno.exigir_conta_apta(%L) $$, :'bruno'));
-- pedido de exclusão: deixa de estar apta
update public.perfil set status = 'exclusao_solicitada' where id = :'bruno';
select throws_ok(format($$ select interno.exigir_conta_apta(%L) $$, :'bruno'), 'P0001', 'conta_em_exclusao');
update public.perfil set status = 'ativo' where id = :'bruno';
-- nova versão dos termos publicada: volta a ficar pendente
insert into public.documento_legal (tipo, versao, titulo, conteudo, hash, publicado_em) values ('termos_uso', 2, 'Termos de uso', 'texto v2', extensions.digest('texto v2', 'sha256'), now());
select is(interno.conta_apta(:'bruno'), false, 'termos novos pendentes');
select throws_ok(format($$ select interno.exigir_conta_apta(%L) $$, :'bruno'), 'P0001', 'aceite_pendente');
select throws_ok($$ update public.aceite_conta set declarou_18 = false $$, 'P0001', 'aceite_imutavel');
update auth.users set phone_confirmed_at = null where id = (select auth_id from public.perfil where id = :'bruno');
select throws_ok(format($$ select interno.exigir_conta_apta(%L) $$, :'bruno'), 'P0001', 'telefone_nao_verificado');
select * from finish();
rollback;
