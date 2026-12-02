-- supabase/tests/database/F00_extensoes.test.sql
begin;
create extension if not exists pgtap with schema extensions;
select plan(5);
select has_extension('pgcrypto');
select has_extension('pg_cron');
select has_schema('cron');
select is(
  encode(extensions.digest('abc', 'sha256'), 'hex'),
  'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
  'sha256 de texto disponível');
-- mesmo texto canônico do vetor do selo (01 §8.2): o banco tem de chegar ao mesmo hash que o Deno e o Dart
select is(
  encode(extensions.digest(convert_to('{"bolao_id":"00000000-0000-0000-0000-000000000001","concurso":3100,"config_versao":1,"formato":"so6","jogos":[{"custo_ct":600,"dezenas":[6,10,17,23,41,58],"ordem":1},{"custo_ct":600,"dezenas":[3,10,17,29,44,51],"ordem":2}],"selada_em":"2026-12-30T23:04:00Z","v":"lista-v1"}', 'UTF8'), 'sha256'), 'hex'),
  'c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541',
  'selo C028-3EBE recomputado no banco');
select * from finish();
rollback;
