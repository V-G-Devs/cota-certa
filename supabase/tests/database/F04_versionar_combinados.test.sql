-- F04.6: versionar_combinados antes do primeiro pagamento confirmado (D-14.4).
begin;
\ir _apoio/F04_cenarios.psql
select plan(11);
select pg_temp.usuario('org') as org \gset
select pg_temp.usuario('outro') as outro \gset
select testes.aceitar_documentos(:'org');
select testes.entrar_como(:'org');
select pg_temp.rascunho_valido(:'org') as b \gset
select pg_temp.rascunho_valido(:'org') as rasc \gset
select throws_ok(format('select public.versionar_combinados(%L, %L)', :'rasc', '{"formato":"equilibrado"}'), 'P0001', 'estado_invalido', 'rascunho edita, não versiona');
select public.publicar_bolao(:'b', 'publicar-versionar');
select public.versionar_combinados(:'b', '{"formato":"equilibrado"}') as v2 \gset
select is((:'v2'::jsonb->>'versao')::int, 2, 'versão 2');
select testes.sair();
select isnt((select hash from combinado_versao where bolao_id = :'b' and versao = 2),
            (select hash from combinado_versao where bolao_id = :'b' and versao = 1), 'hash muda');
select is(:'v2'::jsonb->>'hash_hex', encode((select hash from combinado_versao where bolao_id = :'b' and versao = 2), 'hex'), 'resposta com o hash da versão');
select is((select conteudo->'parametros'->>'formato' from combinado_versao where bolao_id = :'b' and versao = 2), 'equilibrado', 'conteúdo novo');
select is((select formato from bolao where id = :'b'), 'equilibrado', 'bolão atualizado');
select testes.entrar_como(:'org');
select throws_ok(format('select public.versionar_combinados(%L, %L)', :'b', '{"cota_ct":100}'), 'P0001', 'campo_desconhecido');
select throws_ok(format('select public.versionar_combinados(%L, %L)', :'b', '{"formato":"gigante"}'), 'P0001', 'campo_invalido');
select testes.entrar_como(:'outro');
select throws_ok(format('select public.versionar_combinados(%L, %L)', :'b', '{"formato":"so6"}'), 'P0001', 'sem_permissao');
select testes.entrar_servico();
update combinado_versao set travado_em = now() where bolao_id = :'b' and versao = 2;
select testes.entrar_como(:'org');
select throws_ok(format('select public.versionar_combinados(%L, %L)', :'b', '{"formato":"so6"}'), 'P0001', 'regras_travadas');
select testes.sair();
select is((select count(*)::int from evento_auditoria where bolao_id = :'b' and tipo = 'combinados_versionados'), 1, 'evento');
select * from finish();
rollback;
