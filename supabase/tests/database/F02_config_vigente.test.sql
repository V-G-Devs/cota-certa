-- F02.10: config_vigente e recurso_ligado pela versão congelada (unitário). Review Focus 5.
begin;
select plan(23);
\ir _apoio/F02_cenarios.psql
select testes.criar_bolao(:'carlos', 'rascunho') as rasc \gset
-- :b é o bolão aberto do cenário (versão 1 congelada)
select is((public.config_vigente(:'rasc')).versao, 1);
select is(interno.recurso_ligado(:'rasc', 'passe_ligado'), false, 'Passe desligado (D-08)');
select is(interno.recurso_ligado(:'b', 'abacatepay_beta'), false, 'beta AbacatePay desligado (D-07)');
select is(interno.recurso_ligado(:'b', 'otp_whatsapp'), false, 'código por WhatsApp desligado (D-13.19)');
select is(interno.recurso_ligado(:'b', 'nao_existe'), false, 'flag ausente = false');
-- nova versão publicada: fecha a v1 e publica a v2 com preço 700 e Passe ligado (como F15 fará)
update public.config_loteria set vigencia = tstzrange(lower(vigencia), now()) where modalidade = 'megasena' and versao = 1;
select testes.inserir_config('megasena', 2, tstzrange(now(), null), p_preco_base_ct => 700, p_ajuste_flags => '{"passe_ligado": true}');
select is((public.config_vigente(:'rasc')).versao, 2, 'rascunho mostra a vigente');
select is((public.config_vigente(:'b')).versao, 1, 'publicado mantém a congelada');
select is(interno.recurso_ligado(:'rasc', 'passe_ligado'), true, 'rascunho segue a flag vigente');
select is(interno.recurso_ligado(:'b', 'passe_ligado'), false, 'publicado segue a flag congelada');
select throws_ok($$ select public.config_vigente('00000000-0000-0000-0000-00000000dead') $$, 'P0001', 'bolao_inexistente');
select throws_ok($$ select interno.recurso_ligado('00000000-0000-0000-0000-00000000dead', 'passe_ligado') $$, 'P0001', 'bolao_inexistente');
select is(interno.recurso_ligado(null, 'passe_ligado'), true, 'bolão nulo lê a configuração vigente (item 29)');
select ok(not has_function_privilege('authenticated', 'interno.recurso_ligado(uuid,text)', 'EXECUTE') and not has_function_privilege('anon', 'interno.recurso_ligado(uuid,text)', 'EXECUTE'), 'recurso_ligado fechado ao cliente');
-- demais casos
select is((public.config_vigente(:'b')).flags ->> 'passe_ligado', 'false', 'flags lidas da congelada');
select is((public.config_vigente(:'rasc')).preco_base_ct, 700::bigint, 'rascunho vê o preço da v2');
select is((public.config_vigente(:'b')).preco_base_ct, 600::bigint, 'Review Focus 5: publicado mantém o preço da v1');
select is(interno.recurso_ligado(null, 'nao_existe'), false, 'bolão nulo, flag ausente = false');
-- sem configuração vigente: modalidade cuja única versão já expirou → config_indisponivel no rascunho
select testes.inserir_config('expirada', 1, tstzrange('2026-01-01', '2026-02-01')) as cfg_exp \gset
insert into public.concurso (config_id, modalidade, numero, nome, fuso, encerra_apostas_em, sorteio_previsto_em, origem_calendario)
  values (:'cfg_exp', 'expirada', 1, 'Concurso expirado', 'America/Sao_Paulo', '2026-01-30 17:00-03', '2026-01-30 20:00-03', 'teste');
insert into public.bolao (organizador_id, concurso_id, nome)
  values (:'carlos', (select id from public.concurso where modalidade = 'expirada'), 'Rascunho sem config') returning id as rasc_exp \gset
select throws_ok(format($$ select public.config_vigente(%L) $$, :'rasc_exp'), 'P0001', 'config_indisponivel', 'rascunho sem versão vigente');
select throws_ok(format($$ select interno.recurso_ligado(%L, 'passe_ligado') $$, :'rasc_exp'), 'P0001', 'config_indisponivel', 'recurso_ligado sem versão vigente');
select is((public.config_vigente(:'b')).versao, 1, 'publicado não depende da vigente');
select ok(prosecdef and proconfig @> array['search_path=""'] and provolatile = 's', 'config_vigente: definer, stable, search_path vazio') from pg_proc where oid = 'public.config_vigente(uuid)'::regprocedure;
select is(obj_description('public.config_vigente(uuid)'::regprocedure, 'pg_proc'), 'rpc:autenticado');
select ok(has_function_privilege('authenticated', 'public.config_vigente(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.config_vigente(uuid)', 'EXECUTE'), 'config_vigente só para authenticated');
select * from finish();
rollback;
