-- F16.6: entrada_webhook idempotente com quarentena por digest divergente.
begin;
\ir _apoio/F16_cenarios.psql
select plan(12);

select is((select nova from interno.registrar_entrada_webhook('abacatepay','producao','conta_1','log_1',
  extensions.digest('a','sha256'), 'transparent.completed', 'pix_char_1', '{}')), true, 'primeira vez é nova');
select is((select estado from public.entrada_webhook where evento_ref = 'log_1'), 'recebida');
select is((select nova from interno.registrar_entrada_webhook('abacatepay','producao','conta_1','log_1',
  extensions.digest('a','sha256'), 'transparent.completed', 'pix_char_1', '{}')), false, 'repetido não duplica');
select is((select count(*) from public.entrada_webhook)::int, 1);
select is((select estado from interno.registrar_entrada_webhook('abacatepay','producao','conta_1','log_1',
  extensions.digest('b','sha256'), 'transparent.completed', 'pix_char_1', '{}')), 'quarentena', 'mesmo id, corpo diferente');
select is((select evento_ref from public.entrada_webhook where estado = 'quarentena'), 'log_1');
select is((select count(*) from public.ocorrencia where tipo = 'webhook_quarentena')::int, 1);

select lives_ok($$select interno.marcar_entrada_webhook((select id from public.entrada_webhook where evento_ref = 'log_1' and estado <> 'quarentena'), 'erro', 'timeout')$$);
select ok((select proxima_tentativa_em > now() and tentativas = 1 from public.entrada_webhook where evento_ref = 'log_1' and estado <> 'quarentena'),
  'erro agenda nova tentativa com backoff');
-- Vencida: entra no reprocessamento; recebida há menos de 2 min não.
update public.entrada_webhook set proxima_tentativa_em = now() - interval '1 second' where evento_ref = 'log_1' and estado <> 'quarentena';
select ok(exists (select 1 from interno.entradas_para_reprocessar(10) where evento_ref = 'log_1' and estado <> 'quarentena'));
select interno.registrar_entrada_webhook('abacatepay','producao','conta_1','log_2',
  extensions.digest('c','sha256'), 'transparent.completed', 'pix_char_2', '{}');
select ok(not exists (select 1 from interno.entradas_para_reprocessar(10) where evento_ref = 'log_2'),
  'recebida agora fica com o processamento imediato');

-- Cliente não lê nada.
select testes.entrar_como(:'carlos');
select throws_ok($$select * from public.entrada_webhook$$, '42501');
select testes.sair();

select * from finish();
rollback;
