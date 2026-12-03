-- F12 fumaça: as migrações do rateio sobem com tabelas, RPCs, jobs, modelos de aviso e buckets.
begin;
select plan(13);

select has_table('public', 'rateio', 'tabela rateio');
select has_table('public', 'premio_cota', 'tabela premio_cota');
select has_table('public', 'premio_participante', 'tabela premio_participante');

select ok((select bool_and(c.relrowsecurity) from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relname in ('rateio', 'premio_cota', 'premio_participante')),
  'RLS ligada nas três tabelas');

-- As sete RPCs do app: security definer, search_path vazio, comentário rpc:autenticado.
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname in ('confirmar_rateio', 'ler_rateio', 'salvar_chave_premio',
    'ler_repasses', 'declarar_repasse', 'confirmar_recebimento', 'contestar_repasse')
    and p.prosecdef and p.proconfig @> array['search_path=""']
    and obj_description(p.oid, 'pg_proc') = 'rpc:autenticado'), 7,
  'RPCs da F12 com security definer, search_path vazio e rpc:autenticado');

select ok(not exists (
  select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname in ('confirmar_rateio', 'ler_rateio', 'salvar_chave_premio',
    'ler_repasses', 'declarar_repasse', 'confirmar_recebimento', 'contestar_repasse')
    and has_function_privilege('anon', p.oid, 'EXECUTE')),
  'anon não executa RPCs da F12');

-- Nenhuma função interna da F12 fica exposta ao app.
select ok(not exists (
  select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'interno' and p.proname in ('ratear_maior_resto_sql', 'contagens_premio', 'cotas_do_rateio',
    'ler_entrada_rateio', 'calcular_rateio', 'autorizar_comprovante_premio', 'registrar_comprovante_premio',
    'divisao_rateio', 'travar_meu_repasse', 'encerrar_bolao', 'rotina_premios', 'boloes_para_estimar',
    'disparar_estimativas_rateio', 'publicar_estimativa_rateio')
    and (has_function_privilege('authenticated', p.oid, 'EXECUTE')
      or has_function_privilege('anon', p.oid, 'EXECUTE'))),
  'funções internas da F12 fora do alcance de anon e authenticated');

select ok(not exists (
  select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'interno' and p.proname in ('ratear_maior_resto_sql', 'contagens_premio', 'cotas_do_rateio',
    'ler_entrada_rateio', 'calcular_rateio', 'autorizar_comprovante_premio', 'registrar_comprovante_premio',
    'divisao_rateio', 'travar_meu_repasse', 'encerrar_bolao', 'rotina_premios', 'boloes_para_estimar',
    'disparar_estimativas_rateio', 'publicar_estimativa_rateio')
    and not coalesce(p.proconfig @> array['search_path=""'], false)),
  'funções internas da F12 com search_path vazio');

select is((select schedule from cron.job where jobname = 'premios_rotina'), '0 13 * * *',
  'rotina diária às 10h de São Paulo');
select is((select schedule from cron.job where jobname = 'rateio_estimar'), '*/2 * * * *',
  'estimativa a cada dois minutos');

select is((select count(*)::int from public.modelo_aviso where tipo in ('repasse_contestado',
  'chave_premio_pendente', 'rateio_pendente', 'prazo_resgate', 'bolao_encerrado', 'rateio_publicado',
  'premio_enviado', 'premio_recebido', 'premio_pendente')), 9, 'modelos de aviso do prêmio');

select is((select count(*)::int from storage.buckets
  where id in ('comprovantes-resgate', 'comprovantes-repasse') and not public), 2,
  'buckets privados dos comprovantes');

select is((select array_agg(valor_ct order by numero) from interno.ratear_maior_resto_sql(
  100, '[{"cota_id":"00000000-0000-4000-8000-000000000001","numero":1,"peso":1},
         {"cota_id":"00000000-0000-4000-8000-000000000002","numero":2,"peso":1},
         {"cota_id":"00000000-0000-4000-8000-000000000003","numero":3,"peso":1}]'::jsonb) r
  join (values ('00000000-0000-4000-8000-000000000001'::uuid, 1), ('00000000-0000-4000-8000-000000000002'::uuid, 2),
    ('00000000-0000-4000-8000-000000000003'::uuid, 3)) c(cota_id, numero) using (cota_id)),
  '{34,33,33}'::bigint[], 'maior resto responde');

select * from finish();
rollback;
