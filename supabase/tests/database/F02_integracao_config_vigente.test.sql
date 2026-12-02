-- F02.10 (integração): config_vigente chamada pelo app e configuração congelada (Review Focus 5).
begin;
select plan(7);
\ir _apoio/F02_cenarios.psql
select testes.dar_papel(:'b', :'bruno', 'participante');
-- nova versão publicada (como a F15 fará) depois de :b congelar a v1
update public.config_loteria set vigencia = tstzrange(lower(vigencia), now()) where modalidade = 'megasena' and versao = 1;
select testes.inserir_config('megasena', 2, tstzrange(now(), null), p_preco_base_ct => 700, p_ajuste_flags => '{"passe_ligado": true}');
select testes.entrar_como(:'bruno');
select is((public.config_vigente(:'b')).versao, 1, 'participante lê a versão congelada pela RPC');
select is((public.config_vigente(:'b')).preco_base_ct, 600::bigint, 'preço congelado');
select throws_ok(format($$ select interno.recurso_ligado(%L, 'passe_ligado') $$, :'b'), '42501', null, 'cliente não chama recurso_ligado');
select throws_ok($$ select public.config_vigente('00000000-0000-0000-0000-00000000dead') $$, 'P0001', 'bolao_inexistente', 'erro traduzível pelo app');
select throws_ok($$ update public.config_loteria set preco_base_ct = 1 where versao = 1 and modalidade = 'megasena' $$, '42501', null, 'cliente não altera a configuração congelada');
select testes.entrar_anonimo();
select throws_ok(format($$ select public.config_vigente(%L) $$, :'b'), '42501', null, 'anon não chama config_vigente');
select testes.sair();
-- a versão congelada continua imutável para o dono
select throws_ok($$ update public.config_loteria set flags = flags || '{"passe_ligado": true}' where modalidade = 'megasena' and versao = 1 $$, 'P0001', 'config_imutavel', 'congelada não muda nem pelo dono');
select * from finish();
rollback;
