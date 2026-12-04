begin;
select plan(5);
select has_function('public', 'ler_transparencia', array['uuid'], 'transparência instalada');
select has_function('public', 'ler_historico', array['uuid','bigint','integer'], 'histórico instalado');
select has_function('interno', 'verificacao_por_token', array['bytea'], 'busca por token instalada');
select has_function('interno', 'verificacao_por_selo', array['text','text'], 'busca por selo instalada');
select ok(exists (select 1 from public.concurso where modalidade = 'megasena'
  and sorteio_previsto_em = '2026-12-31 20:00:00-03'::timestamptz), 'concurso de desenvolvimento');
select * from finish();
rollback;
