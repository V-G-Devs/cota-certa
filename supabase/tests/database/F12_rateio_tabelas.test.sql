-- F12.1: tabelas rateio, premio_cota, premio_participante e conferencia do maior resto no banco.
begin;
\ir _apoio/F12_cenarios.psql

select plan(13);

-- Tabelas existem
select has_table('public', 'rateio', 'tabela rateio existe');
select has_table('public', 'premio_cota', 'tabela premio_cota existe');
select has_table('public', 'premio_participante', 'tabela premio_participante existe');

-- Exemplo da Virada: 83.999 em 36 cotas
select results_eq(
  $$ select valor_ct, count(*) from interno.ratear_maior_resto_sql(83999, testes.cotas_peso1(36)) group by 1 order by 1 $$,
  $$ values (2333::bigint, 25::bigint), (2334::bigint, 11::bigint) $$,
  '83.999 em 36 cotas -> 25x2333 e 11x2334'
);

select is(
  (select max(c.numero)
     from interno.ratear_maior_resto_sql(83999, testes.cotas_peso1(36)) r
     join jsonb_to_recordset(testes.cotas_peso1(36)) c(cota_id uuid, numero int, peso int) using (cota_id)
    where r.valor_ct = 2334),
  11,
  'cotas 1 a 11 recebem 2.334'
);

select is(
  (select array_agg(valor_ct order by c.numero)
     from interno.ratear_maior_resto_sql(100, testes.cotas_peso1(3)) r
     join jsonb_to_recordset(testes.cotas_peso1(3)) c(cota_id uuid, numero int, peso int) using (cota_id)),
  '{34,33,33}'::bigint[],
  'empate resolvido pelo numero da cota'
);

select is(
  (select sum(valor_ct) from interno.ratear_maior_resto_sql(0, testes.cotas_peso1(36))),
  0::numeric,
  'total zero soma zero'
);

-- Vetor de premio grande (600M + 1 centavo) sem estouro de bigint
select results_eq(
  $$ select valor_ct, count(*) from interno.ratear_maior_resto_sql(60000000001, testes.cotas_peso1(36)) group by 1 order by 1 $$,
  $$ values (1666666666::bigint, 11::bigint), (1666666667::bigint, 25::bigint) $$,
  'premio grande 60.000.000.001 em 36 cotas sem perda de precisao'
);

-- Pesos diferentes (vetor maior_resto.json: 1000 com pesos [1,2] -> [333,667])
select is(
  (select array_agg(valor_ct order by c.numero)
     from interno.ratear_maior_resto_sql(
       1000,
       jsonb_build_array(
         jsonb_build_object('cota_id', '00000000-0000-4000-8000-000000000001', 'numero', 1, 'peso', 1),
         jsonb_build_object('cota_id', '00000000-0000-4000-8000-000000000002', 'numero', 2, 'peso', 2)
       )
     ) r
     join (values
       ('00000000-0000-4000-8000-000000000001'::uuid, 1),
       ('00000000-0000-4000-8000-000000000002'::uuid, 2)
     ) c(cota_id, numero) using (cota_id)),
  '{333,667}'::bigint[],
  'pesos diferentes [1,2] sobre 1000 -> {333,667}'
);

-- Erros de entrada
select throws_ok(
  $$ select * from interno.ratear_maior_resto_sql(-1, testes.cotas_peso1(3)) $$,
  'P0001', 'total_invalido', 'total negativo e recusado'
);

select throws_ok(
  $$ select * from interno.ratear_maior_resto_sql(100, '[]'::jsonb) $$,
  'P0001', 'sem_cotas_elegiveis', 'lista de cotas vazia e recusada'
);

-- RLS ligada e fora do Realtime
select ok(
  not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename in ('rateio', 'premio_cota', 'premio_participante')
  ),
  'tabelas de rateio fora da publicacao Realtime'
);

-- authenticated nao executa interno.ratear_maior_resto_sql
select ok(
  not has_function_privilege('authenticated', 'interno.ratear_maior_resto_sql(bigint, jsonb)', 'EXECUTE'),
  'authenticated nao executa interno.ratear_maior_resto_sql'
);

select * from finish();
rollback;
