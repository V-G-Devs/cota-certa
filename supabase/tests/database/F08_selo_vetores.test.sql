-- F08 (revisão): paridade SQL x vetores/selo.json em todos os casos representáveis no banco.
-- O F08_canonico confere o vetor principal (C028-3EBE); aqui entram "alterar uma dezena" e
-- "alterar um custo" (o caso "fora de ordem/maiúsculas" não existe no banco: jogo.dezenas é sempre
-- crescente e o id é uuid). Valores copiados de vetores/selo.json (vetor é contrato, D-14.6).
-- Por fim, interno.selar grava exatamente o canônico e o hash do vetor.
begin;
\ir _apoio/F08_cenarios.psql
select plan(7);

select pg_temp.lista_vetor() as lista_vetor \gset
select '00000000-0000-0000-0000-000000000001'::uuid as bolao_vetor \gset

-- "alterar uma dezena muda o hash": 58 -> 59 no jogo 1
update public.jogo set dezenas = '{6,10,17,23,41,59}' where lista_id = :'lista_vetor' and ordem = 1;
select is(
  interno.canonico_lista_v1(:'lista_vetor', '2026-12-30T23:04:00Z'::timestamptz),
  '{"bolao_id":"00000000-0000-0000-0000-000000000001","concurso":3100,"config_versao":1,"formato":"so6","jogos":[{"custo_ct":600,"dezenas":[6,10,17,23,41,59],"ordem":1},{"custo_ct":600,"dezenas":[3,10,17,29,44,51],"ordem":2}],"selada_em":"2026-12-30T23:04:00Z","v":"lista-v1"}',
  'vetor "alterar uma dezena": canônico'
);
select is(
  encode(extensions.digest(interno.canonico_lista_v1(:'lista_vetor', '2026-12-30T23:04:00Z'::timestamptz), 'sha256'), 'hex'),
  '0827c283e9f6ae2825194c21cfae0fa37811d6a43edc6a120d6ef44db195ecf2',
  'vetor "alterar uma dezena": hash 0827-C283'
);

-- "alterar um custo muda o hash": jogo 1 de volta, jogo 2 com custo 601
update public.jogo set dezenas = '{6,10,17,23,41,58}' where lista_id = :'lista_vetor' and ordem = 1;
update public.jogo set custo_ct = 601 where lista_id = :'lista_vetor' and ordem = 2;
select is(
  encode(extensions.digest(interno.canonico_lista_v1(:'lista_vetor', '2026-12-30T23:04:00Z'::timestamptz), 'sha256'), 'hex'),
  '6408dcaae9d05699df1d0cb1872f1635705f8fc47e68f7b80ab0894aae6bb9c5',
  'vetor "alterar um custo": hash 6408-DCAA'
);
update public.jogo set custo_ct = 600 where lista_id = :'lista_vetor' and ordem = 2;

-- selar_em com fração de segundo e fuso local cai no mesmo segundo UTC do vetor.
select is(
  interno.canonico_lista_v1(:'lista_vetor', '2026-12-30 20:04:00.999-03'::timestamptz),
  interno.canonico_lista_v1(:'lista_vetor', '2026-12-30T23:04:00Z'::timestamptz),
  'selada_em em UTC e truncada ao segundo no texto canônico'
);

-- O selo gravado pelo banco é o vetor principal, byte a byte.
set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 20:04:00.700-03';
select is(interno.selar(:'bolao_vetor', :'lista_vetor', 'manual') ->> 'codigo_publico', 'C028-3EBE', 'selo do vetor C028-3EBE');
select is(
  (select lista_canonica from public.lista_jogos where id = :'lista_vetor'),
  '{"bolao_id":"00000000-0000-0000-0000-000000000001","concurso":3100,"config_versao":1,"formato":"so6","jogos":[{"custo_ct":600,"dezenas":[6,10,17,23,41,58],"ordem":1},{"custo_ct":600,"dezenas":[3,10,17,29,44,51],"ordem":2}],"selada_em":"2026-12-30T23:04:00Z","v":"lista-v1"}',
  'lista_canonica gravada = canônico do vetor'
);
select is(
  (select encode(hash, 'hex') from public.lista_jogos where id = :'lista_vetor'),
  'c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541',
  'hash gravado = hashHex do vetor'
);

select * from finish();
rollback;
