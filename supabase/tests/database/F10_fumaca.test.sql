-- F10 fumaça: tabelas, buckets privados, RPCs com comentário rpc:autenticado e jobs pg_cron existem.
begin;
select plan(8);

select has_table('public', 'arquivo', 'tabela arquivo');
select has_table('public', 'bilhete', 'tabela bilhete');
select has_table('public', 'bilhete_jogo', 'tabela bilhete_jogo');
select has_table('public', 'carimbo_tempo', 'tabela carimbo_tempo');
select is(
  (select count(*) from storage.buckets where id in ('bilhetes-originais', 'bilhetes-publicos') and not public),
  2::bigint, 'dois buckets privados criados');
select is(
  obj_description('public.ler_cobertura_fotos(uuid)'::regprocedure, 'pg_proc'),
  'rpc:autenticado', 'ler_cobertura_fotos marcada rpc:autenticado');
select is(
  obj_description('public.cobrar_fotos_organizador(uuid)'::regprocedure, 'pg_proc'),
  'rpc:autenticado', 'cobrar_fotos_organizador marcada rpc:autenticado');
select is(
  (select count(*) from cron.job where jobname in ('carimbar_historico', 'avisar_fotos_faltantes')),
  2::bigint, 'dois jobs pg_cron da F10 agendados');

select * from finish();
rollback;
