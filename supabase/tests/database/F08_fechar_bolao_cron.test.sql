-- F08.3: interno.fechar_vencidos() atrasado calcula prazos a partir de bolao.fecha_em, nunca do horário do job.
begin;
\ir _apoio/F08_cenarios.psql
select plan(4);

select pg_temp.bolao_fechavel(10, 8, 1, 2500) as bolao \gset

set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 18:03:00-03';

select is(interno.fechar_vencidos(), 1, 'fecha 1 bolão vencido');
select is((select estado from public.bolao where id = :'bolao'), 'fechado', 'estado = fechado');
select is(
  (select conciliacao_ate from public.bolao where id = :'bolao'),
  '2026-12-30 20:00:00-03'::timestamptz,
  'job atrasado às 18:03 grava conciliacao_ate = 20:00, não 20:03'
);
select is(
  (select selo_limite_em from public.bolao where id = :'bolao'),
  '2026-12-30 22:00:00-03'::timestamptz,
  'job atrasado às 18:03 grava selo_limite_em = 22:00'
);

select * from finish();
rollback;
