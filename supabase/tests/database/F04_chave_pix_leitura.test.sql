-- F04.8: leitura da chave Pix vigente só pelo serviço e dados do Pix de teste (D-13.28, D-14.7).
begin;
\ir _apoio/F04_cenarios.psql
select plan(13);
select pg_temp.usuario('org') as org \gset
select pg_temp.usuario('outro') as outro \gset
select auth_id as org_auth from perfil where id = :'org' \gset
select auth_id as outro_auth from perfil where id = :'outro' \gset
select testes.aceitar_documentos(:'org');
select testes.entrar_como(:'org');
select pg_temp.rascunho_valido(:'org') as b \gset
select (public.criar_bolao('Sem chave', :'concurso_teste', 'ouro', 'chave-sem-chave-pix')->>'bolao_id') as sem \gset
select throws_ok(format('select * from interno.ler_chave_pix_vigente(%L)', :'b'), '42501', null, 'cliente não lê');
select throws_ok(format('select public.servico_pix_teste(%L, %L)', :'b', :'org_auth'), '42501', null, 'cliente não chama o serviço do Pix de teste');
select testes.entrar_anonimo();
select throws_ok(format('select public.servico_pix_teste(%L, %L)', :'b', :'org_auth'), '42501', null, 'anon também não');
select testes.entrar_servico();
select is((select chave from interno.ler_chave_pix_vigente(:'b')), '52998224725', 'serviço lê a chave normalizada');
select is((select versao from interno.ler_chave_pix_vigente(:'b')), 1, 'versão 1 no rascunho');
select is((select codigo from interno.ler_chave_pix_vigente(:'b')), (select codigo from convite where bolao_id = :'b'), 'código do convite ativo');
select public.servico_pix_teste(:'b', :'org_auth') as pix \gset
select is(:'pix'::jsonb->>'chave', '52998224725', 'organizador recebe os dados do Pix de teste');
select is(:'pix'::jsonb->>'nome_recebedor', 'Carlos A. Silva', 'nome do recebedor');
select is(:'pix'::jsonb->>'mascara', '***.982.247-**', 'máscara');
select throws_ok(format('select public.servico_pix_teste(%L, %L)', :'b', :'outro_auth'), 'P0001', 'sem_permissao', 'outro usuário não gera o Pix de teste');
select throws_ok(format('select public.servico_pix_teste(%L, %L)', :'sem', :'org_auth'), 'P0001', 'chave_pix_ausente');
select testes.sair();
select is((select dados_publicaveis from evento_auditoria where bolao_id = :'b' and tipo = 'pix_teste_gerado'), '{"chave_versao":1}'::jsonb,
  'evento pix_teste_gerado sem a chave');
-- depois da publicação, a versão vigente
select testes.entrar_como(:'org');
select public.publicar_bolao(:'b', 'publicar-pix-teste');
select testes.entrar_servico();
select isnt((select chave from interno.ler_chave_pix_vigente(:'b')), null, 'publicado: lê a vigente');
select * from finish();
rollback;
