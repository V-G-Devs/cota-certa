-- F04.4: ler_rascunho (projeção que a Edge simular_jogos e o assistente usam).
begin;
\ir _apoio/F04_cenarios.psql
select plan(9);
select pg_temp.usuario('org') as org \gset
select pg_temp.usuario('outro') as outro \gset
select testes.aceitar_documentos(:'org');
select testes.entrar_como(:'org');
select public.criar_bolao('Bolão da Firma', :'concurso_teste', 'ouro', 'chave-ler-1') as r \gset
select :'r'::jsonb->>'bolao_id' as b, :'r'::jsonb->>'codigo' as codigo \gset
select is(public.ler_rascunho(:'b')->>'passo_rascunho', 'cotas', 'projeção com passo do assistente');
select is((public.ler_rascunho(:'b')->'regras'->>'dezenas_max')::int, 15, 'regras com dezenas_max');
select is((public.ler_rascunho(:'b')->'regras'->>'preco_base_ct')::int, 600, 'regras com o preço base');
select is(public.ler_rascunho(:'b')->>'codigo', :'codigo', 'código do convite');
select is(jsonb_array_length(public.ler_rascunho(:'b')->'combinados'->'itens'), 10, 'B05 lê os combinados do servidor');
select is(public.ler_rascunho(:'b')->'combinados'->'parametros'->>'formato', 'so6', 'combinados com os parâmetros do rascunho');
select testes.entrar_como(:'outro');
select throws_ok(format('select public.ler_rascunho(%L)', :'b'), 'P0001', 'sem_permissao');
select testes.entrar_anonimo();
select throws_ok(format('select public.ler_rascunho(%L)', :'b'), '42501', null, 'anon não chama');
select testes.entrar_como(:'org');
select throws_ok(format('select public.ler_rascunho(%L)', gen_random_uuid()), 'P0001', 'bolao_inexistente');
select * from finish();
rollback;
