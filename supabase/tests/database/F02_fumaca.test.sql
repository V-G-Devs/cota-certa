-- F02 (fumaça): depois de `supabase db reset`, o banco base subiu inteiro e o básico responde.
begin;
select plan(36);
-- esquemas, extensões e papel
select has_schema('interno');
select has_extension('extensions', 'pgcrypto', 'pgcrypto');
select has_extension('extensions', 'btree_gist', 'btree_gist');
select ok(exists (select 1 from pg_roles where rolname = 'cota_equipe'), 'papel cota_equipe');
-- tabelas centrais
select has_table('public'::name, t::name) from unnest(array['perfil','config_loteria','concurso','bolao','bolao_papel',
  'equipe_papel','evento_auditoria','comando_idempotente']) t;
-- funções de nome fixo (plano mestre) e helpers
select has_function('public', 'travar_bolao', array['uuid']);
select has_function('public', 'exigir_papel', array['uuid','text[]']);
select has_function('public', 'registrar_evento', array['uuid','text','uuid','jsonb']);
select has_function('public', 'config_vigente', array['uuid']);
select has_function('public', 'executar_idempotente', array['text','text']);
select has_function('public', 'executar_idempotente', array['text','text','jsonb']);
select has_function('interno', 'falhar', array['text','text']);
select has_function('interno', 'jcs', array['jsonb']);
select has_function('interno', 'perfil_atual', array[]::text[]);
select has_function('interno', 'config_atual', array['text']);
select has_function('interno', 'tem_papel', array['uuid','text[]']);
select has_function('interno', 'eh_equipe', array[]::text[]);
select has_function('interno', 'exigir_sem_suspensao', array['uuid','uuid']);
select has_function('interno', 'recurso_ligado', array['uuid','text']);
select has_function('interno', 'primeira_quebra_cadeia', array['uuid']);
-- seed da Virada 2026
select is((select count(*) from public.concurso where modalidade = 'megasena' and numero = 0 and nome = 'Mega da Virada 2026')::int, 1, 'concurso da Virada 2026');
select is((interno.config_atual('megasena')).versao, 1, 'configuração megasena v1 vigente');
select is((interno.config_atual('megasena')).flags, '{"passe_ligado": false, "abacatepay_beta": false, "otp_whatsapp": false}'::jsonb, 'flags padrão desligadas');
-- leituras básicas como o app
select testes.entrar_anonimo();
select is((select count(*) from public.config_loteria where modalidade = 'megasena')::int, 1, 'anon lê a configuração publicada');
select is((select count(*) from public.concurso)::int >= 1, true, 'anon lê os concursos');
select testes.sair();
\ir _apoio/F02_cenarios.psql
select testes.entrar_como(:'carlos');
select is((select nome from public.bolao where id = :'b'), 'Bolão da Firma 2026', 'organizador lê o próprio bolão');
select is((public.config_vigente(:'b')).versao, 1, 'config_vigente responde');
select testes.sair();
-- ponta a ponta mínima: evento, idempotência e JCS
select is(public.registrar_evento(:'b', 'bolao_criado', :'carlos', '{}'), 1::bigint, 'registrar_evento grava');
select is(interno.primeira_quebra_cadeia(:'b'), null::bigint, 'cadeia íntegra');
select * from finish();
rollback;
