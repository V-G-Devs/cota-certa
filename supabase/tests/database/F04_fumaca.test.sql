-- F04 (fumaça): depois de `supabase db reset`, criar e publicar bolão subiram inteiros e o básico responde.
begin;
\ir _apoio/F04_cenarios.psql
select plan(29);
-- tabelas da fase
select has_table('public'::name, t::name)
  from unnest(array['grupo', 'grupo_membro', 'combinado_versao', 'convite', 'chave_pix_historico']) t;
-- RPCs do app e o serviço do Pix de teste
select has_function('public', f, a) from (values
  ('listar_concursos_disponiveis', array[]::text[]), ('criar_bolao', array['text','uuid','text','text']),
  ('editar_rascunho', array['uuid','jsonb']), ('ler_rascunho', array['uuid']),
  ('publicar_bolao', array['uuid','text']), ('versionar_combinados', array['uuid','jsonb']),
  ('ler_painel', array['uuid']), ('listar_meus_boloes', array['text','integer']),
  ('mascarar_chave_pix', array['text','text']), ('servico_pix_teste', array['uuid','uuid'])) x(f, a);
-- pontos de extensão e helpers usados por outras fases
select has_function('interno', f, a) from (values
  ('regras_bolao', array['uuid']), ('contagens_cotas', array['uuid']), ('pendencias_painel', array['uuid']),
  ('apos_publicar', array['uuid']), ('compromisso_semente', array['uuid','bytea']),
  ('ler_chave_pix_vigente', array['uuid']), ('expirar_rascunhos', array[]::text[])) x(f, a);
select ok(exists (select 1 from cron.job where jobname = 'expirar_rascunhos'), 'job de expiração agendado');
select is((select count(*)::int from vault.secrets where name in ('cifra_chave_pix', 'chave_dados_v1', 'chave_token_cota_v1')),
  3, 'segredos da cifra no Vault');
-- ponta a ponta mínima: conta apta → criar → chave → publicar → meus bolões → painel
select pg_temp.usuario('fumaca') as org \gset
select testes.aceitar_documentos(:'org');
select testes.entrar_como(:'org');
select pg_temp.rascunho_valido(:'org') as b \gset
select is(public.ler_rascunho(:'b')->>'passo_rascunho', 'combinados', 'rascunho com chave vai para combinados');
select is(public.publicar_bolao(:'b', 'publicar-fumaca-f04')->>'estado', 'aberto', 'publicado');
select is((public.listar_meus_boloes()->'itens'->0->'contagens'->>'livres')::int, 40, 'meus bolões com contagens');
select is(public.ler_painel(:'b')->'etapas'->0->>'situacao', 'atual', 'painel com etapa Aberto atual');
select testes.sair();
select is(interno.primeira_quebra_cadeia(:'b'), null, 'cadeia de hash da auditoria válida');
select * from finish();
rollback;
