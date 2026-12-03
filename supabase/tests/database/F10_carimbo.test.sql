-- F10.5: trigger enfileirar_carimbo, carimbos_pendentes, falhar_carimbo (backoff),
-- gravar_carimbo (preenche bilhete.carimbo_id) e job pg_cron carimbar_historico sem segredo.
begin;
set local cota.ambiente = 'teste';
\ir _apoio/F10_cenarios.psql
select plan(11);

set local cota.agora = '2026-12-31 15:00:00-03';
select interno.registrar_bilhete(:'bolao', :'organizador', :'orig', :'red', :'h1', array[:'jogo1']::uuid[], 'camera', null) as res_foto \gset
select (:'res_foto'::jsonb->>'evento_seq')::bigint as seq_foto,
       (:'res_foto'::jsonb->>'bilhete_id')::uuid as bilhete_id \gset
select id as carimbo from public.carimbo_tempo where bolao_id = :'bolao' and seq = :seq_foto \gset

select is(
  (select count(*) from public.carimbo_tempo where bolao_id = :'bolao' and seq = :seq_foto and estado = 'pendente'),
  1::bigint, 'evento de foto enfileira carimbo');

select is(
  (select hash_ancorado from public.carimbo_tempo where id = :'carimbo'),
  (select hash from public.evento_auditoria where bolao_id = :'bolao' and seq = :seq_foto),
  'ancora o hash da ponta');

select is(
  (select count(*) from interno.carimbos_pendentes(20) where id = :'carimbo'),
  1::bigint, 'carimbos_pendentes retorna pendente vencido');

select lives_ok(
  format($$ select interno.falhar_carimbo(%L, 'tempo esgotado') $$, :'carimbo'),
  'falha registrada');

select is(
  (select (estado, tentativas)::text from public.carimbo_tempo where id = :'carimbo'),
  '(erro,1)', 'test_falha_reagenda');

select lives_ok(
  format($$ select interno.gravar_carimbo(%L, 'tsa-teste', '\x3082'::bytea, '2026-12-31 21:10:00-03') $$, :'carimbo'),
  'grava token');

select is(
  (select carimbo_id from public.bilhete where id = :'bilhete_id'),
  :'carimbo'::uuid, 'gravar_carimbo preenche bilhete.carimbo_id até a seq ancorada');

-- Lote concorrente do pg_cron (a trava de carimbos_pendentes não dura entre chamadas da Edge):
-- o token já gravado vale; segunda gravação e falha tardia não mexem nele.
select lives_ok(
  format($$ select interno.gravar_carimbo(%L, 'outro-tsa', '083'::bytea, '2026-12-31 21:20:00-03') $$, :'carimbo'),
  'segunda gravação do mesmo carimbo não falha o lote');
select lives_ok(
  format($$ select interno.falhar_carimbo(%L, 'resposta atrasada') $$, :'carimbo'),
  'falha tardia de um carimbo já gravado não falha o lote');
select is(
  (select (estado, emissor, token, carimbado_em, tentativas)::text from public.carimbo_tempo where id = :'carimbo'),
  (select ('carimbado', 'tsa-teste', decode('3082', 'hex'), '2026-12-31 21:10:00-03'::timestamptz, 1)::text),
  'carimbo gravado é imutável: mantém token, emissor, horário e estado');

select is(
  (select count(*) from cron.job where jobname = 'carimbar_historico' and command ~* '(bearer|token_servico|eyJ)'),
  0::bigint, 'job sem segredo no texto');

select * from finish();
rollback;
