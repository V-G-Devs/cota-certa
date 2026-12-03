-- F11 (revisão, integração): grants, RLS e search_path de todos os objetos da fase.
-- Tabelas só por RPC (RLS ligada e nenhum privilégio para anon, authenticated, service_role ou cota_equipe);
-- funções com search_path vazio; só ler_resultado_bolao é do app (authenticated); anon não executa nada;
-- aplicar_resultado e a conferência só pelo serviço (nunca pelo login da equipe).
begin;
select plan(8);

select is(
  (select array_agg(c.relname::text order by c.relname)
     from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relname in ('resultado', 'resultado_confirmacao', 'conferencia_jogo', 'resultado_aplicacao', 'resultado_despacho')
      and c.relrowsecurity),
  array['conferencia_jogo', 'resultado', 'resultado_aplicacao', 'resultado_confirmacao', 'resultado_despacho'],
  'tabelas da F11 com RLS ligada');

select is(
  (select count(*)
     from information_schema.role_table_grants g
    where g.table_schema = 'public'
      and g.table_name in ('resultado', 'resultado_confirmacao', 'conferencia_jogo', 'resultado_aplicacao', 'resultado_despacho')
      and g.grantee in ('anon', 'authenticated', 'service_role', 'cota_equipe', 'PUBLIC')),
  0::bigint,
  'tabelas da F11 sem privilégio direto para os papéis da aplicação');

create temp table f11_funcoes as
select p.oid, p.proconfig, n.nspname || '.' || p.proname as nome
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where (n.nspname = 'interno' and p.proname in (
          'resultado_confirmacao_append_only', 'hash_resultado', 'validar_faixas', 'exigir_operador_resultado',
          'vinculo_operador', 'propor_resultado', 'alertar_equipe_resultado', 'confirmar_resultado',
          'deve_buscar_resultado', 'deve_alertar_sem_resultado', 'boloes_para_processar',
          'disparar_busca_resultado', 'disparar_processamento_resultado', 'ler_entrada_conferencia',
          'resumo_faixas_texto', 'aplicar_resultado', 'contagens_jogo', 'reservar_despacho_resultado',
          'reservar_busca_resultado', 'reservar_processamento_resultado'))
    or (n.nspname = 'public' and p.proname = 'ler_resultado_bolao');

select is((select count(*) from f11_funcoes), 21::bigint, 'todas as funções da F11 encontradas');

select is(
  (select array_agg(nome order by nome) from f11_funcoes
    where not coalesce('search_path=""' = any(proconfig), false)),
  null,
  'todas as funções da F11 com search_path vazio');

select is(
  (select array_agg(nome order by nome) from f11_funcoes where has_function_privilege('anon', oid, 'execute')),
  null,
  'anon não executa nenhuma função da F11');

select is(
  (select array_agg(nome order by nome) from f11_funcoes where has_function_privilege('authenticated', oid, 'execute')),
  array['public.ler_resultado_bolao'],
  'authenticated executa só ler_resultado_bolao');

select is(
  (select array_agg(nome order by nome) from f11_funcoes
    where has_function_privilege('cota_equipe', oid, 'execute')
      and nome in ('interno.aplicar_resultado', 'interno.ler_entrada_conferencia', 'interno.contagens_jogo',
                   'interno.boloes_para_processar', 'interno.reservar_processamento_resultado',
                   'interno.reservar_busca_resultado', 'interno.disparar_busca_resultado',
                   'interno.disparar_processamento_resultado')),
  null,
  'login da equipe não aplica conferência nem dispara os jobs');

select is(
  (select array_agg(nome order by nome) from f11_funcoes
    where has_function_privilege('cota_equipe', oid, 'execute')
      and nome in ('interno.propor_resultado', 'interno.confirmar_resultado')),
  array['interno.confirmar_resultado', 'interno.propor_resultado'],
  'login da equipe propõe e confirma pelo SQL (a função confere o papel e o login)');

select * from finish();
rollback;
