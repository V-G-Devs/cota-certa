-- F02.11: varredura permanente de segurança (prefixo zz: roda depois dos outros testes).
-- Nunca afrouxar: se falhar, corrigir a migração que criou o objeto. As fases seguintes só acrescentam.
begin;
select plan(27);
select is(array(select c.relname::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity), '{}'::text[], 'toda tabela de public com RLS');
select is(array(select c.relname::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind = 'r' and (has_table_privilege('authenticated', c.oid, 'INSERT') or has_table_privilege('authenticated', c.oid, 'UPDATE') or has_table_privilege('authenticated', c.oid, 'DELETE')
    or has_table_privilege('anon', c.oid, 'INSERT') or has_table_privilege('anon', c.oid, 'UPDATE') or has_table_privilege('anon', c.oid, 'DELETE')
    or has_table_privilege('anon', c.oid, 'TRUNCATE') or has_table_privilege('authenticated', c.oid, 'TRUNCATE'))), '{}'::text[], 'cliente não escreve direto');
select is(array(select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname in ('public','interno') and p.prosecdef and not ('search_path=""' = any(coalesce(p.proconfig, '{}')))), '{}'::text[], 'definer com search_path vazio');
select is(array(select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.prosecdef and has_function_privilege('anon', p.oid, 'EXECUTE') and coalesce(obj_description(p.oid, 'pg_proc'), '') <> 'rpc:anon'), '{}'::text[], 'anon só executa rpc:anon');
select is(array(select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.prosecdef and has_function_privilege('authenticated', p.oid, 'EXECUTE') and coalesce(obj_description(p.oid, 'pg_proc'), '') not in ('rpc:anon','rpc:autenticado')), '{}'::text[], 'authenticated só executa rpc:*');
select is(array(select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and obj_description(p.oid, 'pg_proc') like 'rpc:%' and obj_description(p.oid, 'pg_proc') not in ('rpc:anon','rpc:autenticado')), '{}'::text[], 'comentário rpc: só anon ou autenticado');
select is(array(select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'interno' and has_function_privilege('anon', p.oid, 'EXECUTE')), '{}'::text[], 'anon não executa nada de interno');
select is(array(select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'interno' and has_function_privilege('authenticated', p.oid, 'EXECUTE') order by 1), array['interno.tem_papel(uuid,text[])'], 'authenticated só executa interno.tem_papel (RLS)');
select ok(not has_schema_privilege('anon', 'interno', 'USAGE') and not has_schema_privilege('authenticated', 'interno', 'USAGE'), 'interno fechado');
select is(array(select t from unnest(array['public.equipe_papel','public.comando_idempotente']) t
  where has_table_privilege('anon', t, 'SELECT') or has_table_privilege('authenticated', t, 'SELECT')
    or exists (select 1 from pg_policies pp where pp.schemaname || '.' || pp.tablename = t)), '{}'::text[], 'equipe_papel e comando_idempotente fechadas ao cliente');
select is(array(select t from unnest(array['public.bolao','public.perfil','public.bolao_papel','public.comando_idempotente','public.equipe_papel','public.pagamento','public.participante_privado','public.reserva','public.ajuste_cota','public.chave_pix_historico','public.conexao_abacatepay','public.auditoria_equipe','public.ocorrencia','public.ocorrencia_privado','public.ocorrencia_decisao','public.aceite_conta','public.pedido_privacidade']) t
  where to_regclass(t) is not null and exists (select 1 from pg_publication_tables pt where pt.pubname = 'supabase_realtime' and pt.schemaname || '.' || pt.tablename = t)), '{}'::text[], 'tabelas privadas fora do Realtime');
-- extras da F02
select is(array(select c.relname::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r','p','v','m','f') and has_any_column_privilege('anon', c.oid, 'SELECT')
    and c.relname not in ('config_loteria', 'concurso')), '{}'::text[], 'anon só lê config_loteria e concurso');
select ok(not has_table_privilege('service_role', 'public.evento_auditoria', 'INSERT,UPDATE,DELETE,TRUNCATE'), 'auditoria append-only também para service_role');
-- revisão final: views, tabelas particionadas e privilégio de coluna também contam
select is(array(select c.relname::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r','p','v','m','f')
    and (has_any_column_privilege('anon', c.oid, 'INSERT') or has_any_column_privilege('anon', c.oid, 'UPDATE')
      or has_any_column_privilege('authenticated', c.oid, 'INSERT') or has_any_column_privilege('authenticated', c.oid, 'UPDATE'))), '{}'::text[], 'cliente sem escrita nem por coluna');
select is(array(select c.relname::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('v','m')
    and (has_any_column_privilege('anon', c.oid, 'SELECT') or has_any_column_privilege('authenticated', c.oid, 'SELECT'))
    and not coalesce('security_invoker=true' = any (c.reloptions), false)), '{}'::text[], 'view legível pelo cliente só com security_invoker');
select ok(not has_table_privilege('service_role', 'public.equipe_papel', 'INSERT,UPDATE,DELETE,TRUNCATE'), 'equipe_papel sem escrita para service_role');
-- F03: o hash do recibo de exclusão e os contadores de consulta nunca chegam ao cliente
select is(array(select c from unnest(array['recibo_hash','falhas_consulta','ultima_falha_consulta_em','ultima_falha','ultima_falha_em']) c
  where to_regclass('public.pedido_privacidade') is not null
    and (has_column_privilege('anon', 'public.pedido_privacidade', c, 'SELECT') or has_column_privilege('authenticated', 'public.pedido_privacidade', c, 'SELECT'))), '{}'::text[], 'pedido_privacidade sem recibo_hash para o cliente');
-- F14.1: caixa de avisos e catálogo só mudam por enfileirar_aviso / migração, nem pela Edge
select is(array(select t from unnest(array['public.notificacao','public.modelo_aviso']) t
  where has_table_privilege('service_role', t, 'INSERT') or has_table_privilege('service_role', t, 'UPDATE')
    or has_table_privilege('service_role', t, 'DELETE') or has_table_privilege('service_role', t, 'TRUNCATE')), '{}'::text[],
  'F14.1: notificacao e modelo_aviso sem escrita para service_role');
-- F15.1: trilha da equipe fechada a todos os papéis de aplicação (leitura e escrita só por RPC)
select is(array(select r from unnest(array['anon','authenticated','service_role','cota_equipe']) r
  where has_table_privilege(r, 'public.auditoria_equipe', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE')), '{}'::text[],
  'F15.1: auditoria_equipe sem acesso direto de nenhum papel de aplicação');
-- F15.2: fila de ocorrências, relato e decisões fechados a todos os papéis de aplicação
select is(array(select r || ':' || t from unnest(array['anon','authenticated','service_role','cota_equipe']) r,
    unnest(array['public.ocorrencia','public.ocorrencia_privado','public.ocorrencia_decisao']) t
  where has_table_privilege(r, t, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE')), '{}'::text[],
  'F15.2: ocorrencia, ocorrencia_privado e ocorrencia_decisao sem acesso direto de nenhum papel de aplicação');
-- controles negativos: a varredura de fato pega cada tipo de erro (objetos desfeitos no rollback)
create table public.f02_zz_sem_rls (id int);
select ok('f02_zz_sem_rls' = any (array(select c.relname::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity)), 'controle: tabela sem RLS é apontada');
create function public.f02_zz_definer_sem_path() returns int language sql security definer as 'select 1';
select ok('public.f02_zz_definer_sem_path()'::regprocedure = any (array(select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname in ('public','interno') and p.prosecdef and not ('search_path=""' = any(coalesce(p.proconfig, '{}'))))), 'controle: definer sem search_path é apontada');
create function public.f02_zz_rpc_sem_comentario() returns int language sql security definer set search_path = '' as 'select 1';
grant execute on function public.f02_zz_rpc_sem_comentario() to authenticated;
select ok('public.f02_zz_rpc_sem_comentario()'::regprocedure = any (array(select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.prosecdef and has_function_privilege('authenticated', p.oid, 'EXECUTE') and coalesce(obj_description(p.oid, 'pg_proc'), '') not in ('rpc:anon','rpc:autenticado'))), 'controle: RPC sem comentário rpc: é apontada');
create function interno.f02_zz_aberta() returns int language sql as 'select 1';
grant execute on function interno.f02_zz_aberta() to authenticated;
select ok('interno.f02_zz_aberta()' = any (array(select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'interno' and has_function_privilege('authenticated', p.oid, 'EXECUTE'))), 'controle: função de interno aberta é apontada');
grant update (nome) on public.perfil to authenticated;
select ok('perfil' = any (array(select c.relname::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r','p','v','m','f')
    and (has_any_column_privilege('authenticated', c.oid, 'INSERT') or has_any_column_privilege('authenticated', c.oid, 'UPDATE')))), 'controle: UPDATE por coluna é apontado');
create view public.f02_zz_view as select id, semente_cifrada from public.bolao;
grant select on public.f02_zz_view to anon;
select ok('f02_zz_view' = any (array(select c.relname::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('v','m') and has_any_column_privilege('anon', c.oid, 'SELECT')
    and not coalesce('security_invoker=true' = any (c.reloptions), false))), 'controle: view sem security_invoker é apontada');
select ok('f02_zz_view' = any (array(select c.relname::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r','p','v','m','f') and has_any_column_privilege('anon', c.oid, 'SELECT')
    and c.relname not in ('config_loteria', 'concurso'))), 'controle: view legível por anon é apontada');
select * from finish();
rollback;
