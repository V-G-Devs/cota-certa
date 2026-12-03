-- F02.2: JCS (RFC 8785) no banco (unitário). Review Focus 1 e 2.
begin;
select plan(19);
-- vetor do selo do 01 §8.2 (chaves fora de ordem na entrada)
select is(
  interno.jcs('{"v":"lista-v1","selada_em":"2026-12-30T23:04:00Z","jogos":[{"ordem":1,"dezenas":[6,10,17,23,41,58],"custo_ct":600},{"ordem":2,"dezenas":[3,10,17,29,44,51],"custo_ct":600}],"formato":"so6","config_versao":1,"concurso":3100,"bolao_id":"00000000-0000-0000-0000-000000000001"}'),
  '{"bolao_id":"00000000-0000-0000-0000-000000000001","concurso":3100,"config_versao":1,"formato":"so6","jogos":[{"custo_ct":600,"dezenas":[6,10,17,23,41,58],"ordem":1},{"custo_ct":600,"dezenas":[3,10,17,29,44,51],"ordem":2}],"selada_em":"2026-12-30T23:04:00Z","v":"lista-v1"}',
  'vetor do selo: forma canônica');
select is(
  encode(extensions.digest(convert_to(interno.jcs('{"v":"lista-v1","selada_em":"2026-12-30T23:04:00Z","jogos":[{"ordem":1,"dezenas":[6,10,17,23,41,58],"custo_ct":600},{"ordem":2,"dezenas":[3,10,17,29,44,51],"custo_ct":600}],"formato":"so6","config_versao":1,"concurso":3100,"bolao_id":"00000000-0000-0000-0000-000000000001"}'), 'UTF8'), 'sha256'), 'hex'),
  'c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541',
  'vetor do selo: hash C028-3EBE');
select is(interno.jcs('{"b":1,"aa":2}'), '{"aa":2,"b":1}', 'Review Focus 1: ordem lexicográfica, não a do jsonb');
select isnt(interno.jcs('{"b":1,"aa":2}'), ('{"b":1,"aa":2}'::jsonb)::text, 'Review Focus 1: jcs difere do jsonb::text');
select is(interno.jcs('{"b":"a\"b\nc","a":[true,null,-5]}'), '{"a":[true,null,-5],"b":"a\"b\nc"}', 'escapes curtos e literais');
select is(interno.jcs('{"nome":"Bolão"}'), '{"nome":"Bolão"}', 'UTF-8 sem escape');
select is(interno.jcs('{"s":"tab\tbarra\\ ctl\u001f"}'), '{"s":"tab\tbarra\\ ctl\u001f"}', 'controle em \u00xx minúsculo');
select is(interno.jcs('{"s":" "}'), E'{"s":" "}', 'U+2028 sem escape (RFC 8785)');
select is(interno.jcs('{}'), '{}', 'objeto vazio');
select is(interno.jcs('[]'), '[]', 'array vazio');
select is(interno.jcs('[3,1,2]'), '[3,1,2]', 'array mantém a ordem');
select is(interno.jcs('{"z":{"b":[{"d":1,"c":2}],"a":null}}'), '{"z":{"a":null,"b":[{"c":2,"d":1}]}}', 'aninhado ordena em todos os níveis');
select is(interno.jcs('{"x":1.0,"y":1e2,"w":-0}'), '{"w":0,"x":1,"y":100}', 'inteiros escritos sem fração nem expoente');
select is(interno.jcs('{"max":9007199254740991,"min":-9007199254740991}'), '{"max":9007199254740991,"min":-9007199254740991}', 'limites 2^53-1 aceitos');
select is(interno.jcs('"texto"'), '"texto"', 'escalar string');
select is(interno.jcs(null), null, 'strict: nulo SQL devolve nulo');
select throws_ok($$ select interno.jcs('{"x":1.5}') $$, 'P0001', 'jcs_valor_invalido', 'Review Focus 2: decimal recusado');
select throws_ok($$ select interno.jcs('{"x":9007199254740992}') $$, 'P0001', 'jcs_valor_invalido', 'Review Focus 2: acima de 2^53-1 recusado');
select throws_ok($$ select interno.jcs('{"x":[{"y":-9007199254740992}]}') $$, 'P0001', 'jcs_valor_invalido', 'Review Focus 2: negativo abaixo de -(2^53-1) aninhado recusado');
select * from finish();
rollback;
