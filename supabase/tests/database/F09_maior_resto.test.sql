-- F09.1: interno.distribuir_maior_resto, o mesmo contrato de distribuirMaiorResto do F01 (D-13.5).
-- Casos do vetor de ouro vetores/maior_resto.json (01 §8.1 e §8.4), copiados aqui porque o pgTAP
-- não lê arquivos do repositório; se o vetor mudar, ele ganha versão nova e este teste também.
begin;
select plan(14);

-- casos do plano
select is(interno.distribuir_maior_resto(600, array_fill(1, array[36]), array(select generate_series(1,36))),
  array_fill(17::bigint, array[24]) || array_fill(16::bigint, array[12]), '600 em 36 cotas: 1–24 recebem 17, 25–36 recebem 16');
select is(interno.distribuir_maior_resto(100, array[1,1,1], array[1,2,3]), array[34,33,33]::bigint[], 'empate vai à cota 1');
select is(interno.distribuir_maior_resto(83999, array_fill(1, array[36]), array(select generate_series(1,36))),
  array_fill(2334::bigint, array[11]) || array_fill(2333::bigint, array[25]), 'exemplo da Virada');
select throws_ok($$ select interno.distribuir_maior_resto(10, array[]::int[], array[]::int[]) $$, 'P0001', 'pesos_invalidos', 'sem cotas');

-- demais casos válidos do vetor
select is(interno.distribuir_maior_resto(100, array[1,1,1], array[3,1,2]), array[33,34,33]::bigint[],
  'vetor: empate com entrada fora de ordem decide pelo número, não pela posição');
select is(interno.distribuir_maior_resto(1000, array[1,2], array[1,2]), array[333,667]::bigint[], 'vetor: pesos diferentes');
select is(interno.distribuir_maior_resto(0, array[1,1], array[1,2]), array[0,0]::bigint[], 'vetor: total zero');

-- inválidos do vetor
select throws_ok($$ select interno.distribuir_maior_resto(10, array[0,0], array[1,2]) $$, 'P0001', 'pesos_invalidos', 'vetor: soma dos pesos zero');
select throws_ok($$ select interno.distribuir_maior_resto(-1, array[1], array[1]) $$, 'P0001', 'total_invalido', 'vetor: total negativo');
select throws_ok($$ select interno.distribuir_maior_resto(10, array[1,1], array[1]) $$, 'P0001', 'entrada_invalida', 'vetor: tamanhos diferentes');
select throws_ok($$ select interno.distribuir_maior_resto(10, array[1,1], array[1,1]) $$, 'P0001', 'entrada_invalida', 'vetor: desempate repetido');
select throws_ok($$ select interno.distribuir_maior_resto(10, array[1,-1,2], array[1,2,3]) $$, 'P0001', 'pesos_invalidos', 'peso negativo');

-- soma sempre exata e sem overflow em valores grandes (total × peso passa de 2^63 em bigint)
select is((select sum(x) from unnest(interno.distribuir_maior_resto(9000000000000000000, array[3,7,11], array[1,2,3])) x),
  9000000000000000000::numeric, 'soma fecha com total grande');
select is(provolatile::text, 'i', 'immutable')
  from pg_proc where oid = 'interno.distribuir_maior_resto(bigint,integer[],integer[])'::regprocedure;

select * from finish();
rollback;
