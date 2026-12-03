-- F03 (fumaça): depois de `supabase db reset`, login e conta subiram inteiros e o básico responde.
begin;
\ir _apoio/F03_cenarios.psql
select plan(28);
-- tabelas, trigger e job
select has_table('public'::name, t::name) from unnest(array['documento_legal','aceite_conta','pedido_privacidade']) t;
select ok(exists (select 1 from pg_trigger where tgname = 'cota_certa_sincronizar_perfil' and tgrelid = 'auth.users'::regclass), 'trigger do perfil em auth.users');
select ok(exists (select 1 from cron.job where jobname = 'processar_pedidos_privacidade'), 'job da exclusão agendado');
-- RPCs do app e helpers usados por outras fases
select has_function('public', f, a) from (values
  ('ler_documentos_vigentes', array[]::text[]), ('registrar_aceites_conta', array['jsonb','boolean']),
  ('ler_minha_conta', array[]::text[]), ('atualizar_perfil', array['text','text','integer']),
  ('ler_recursos_login', array[]::text[]), ('listar_meus_boloes', array['text','integer']),
  ('consultar_impedimentos_exclusao', array[]::text[]), ('solicitar_exclusao', array['text','text']),
  ('consultar_pedido_privacidade', array['text','text']), ('reemitir_recibo_exclusao', array[]::text[])) x(f, a);
select has_function('interno', f, a) from (values
  ('conta_apta', array['uuid']), ('exigir_conta_apta', array['uuid']), ('aceites_pendentes', array['uuid']),
  ('nome_curto_de', array['text']), ('impedimentos_exclusao', array['uuid']), ('desvincular_titular', array['uuid']),
  ('processar_pedidos_privacidade', array['integer'])) x(f, a);
-- seed: dois documentos v1 vigentes
select is((select count(*) from public.ler_documentos_vigentes())::int, 2, 'termos e política vigentes');
-- ponta a ponta mínima: conta nova → aceite → apta → lista → pedido de exclusão → execução
insert into auth.users (id, aud, role, phone, phone_confirmed_at) values ('00000000-0000-0000-0000-00000000f03f', 'authenticated', 'authenticated', '5569900000009', now());
select id as p from public.perfil where auth_id = '00000000-0000-0000-0000-00000000f03f' \gset
select testes.entrar_como(:'p');
select lives_ok($$ select public.registrar_aceites_conta('{"termos_uso":1,"politica_privacidade":1}', true) $$, 'aceite');
select is(public.atualizar_perfil('Pessoa Fumaça', null, 1)->>'nome_curto', 'Pessoa F.', 'nome');
select is(public.listar_meus_boloes()->'itens', '[]'::jsonb, 'lista vazia');
select ok((public.solicitar_exclusao('EXCLUIR', 'chave-fumaca-f03')->>'protocolo') like 'PRV-%', 'pedido de exclusão');
select testes.sair();
select is(interno.processar_pedidos_privacidade(), 1, 'exclusão executada');
select * from finish();
rollback;
