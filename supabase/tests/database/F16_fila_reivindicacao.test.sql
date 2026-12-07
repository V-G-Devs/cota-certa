-- PGX-403 (S8): cada entrada da fila tem um único token vigente.
begin;
\ir _apoio/F16_cenarios.psql
select plan(11);

insert into public.entrada_webhook (provedor, ambiente, conta_ref, evento_ref, digest, tipo, recebida_em)
values ('abacatepay', 'dev', 'conta_fila', 'evento_fila', extensions.digest('a', 'sha256'),
  'transparent.completed', now() - interval '3 minutes') returning id as entrada \gset

create temporary table primeira_reivindicacao as
  select * from interno.entradas_para_reprocessar(1);
select is((select id from primeira_reivindicacao), :'entrada'::uuid, 'a primeira rodada reivindica a entrada');
select ok((select estado = 'processando' and reivindicacao is not null and reivindicada_em = now()
  from public.entrada_webhook where id = :'entrada'), 'a reivindicação é persistida antes da consulta ao provedor');
select is((select count(*) from interno.entradas_para_reprocessar(1)), 0::bigint,
  'uma segunda rodada não recebe a entrada com reivindicação vigente');

select testes.f16_beta(true);
select vault.create_secret('http://exemplo.invalid/functions/v1', 'url_funcoes') where not exists
  (select 1 from vault.secrets where name = 'url_funcoes');
select vault.create_secret('token-de-teste', 'token_servico') where not exists
  (select 1 from vault.secrets where name = 'token_servico');
select is(interno.disparar_reconciliacao(), null::bigint, 'o cron não dispara só por uma reivindicação vigente');

update public.entrada_webhook set reivindicada_em = now() - interval '6 minutes' where id = :'entrada';
select isnt(interno.disparar_reconciliacao(), null::bigint, 'só uma reivindicação vencida já faz o cron chamar a Edge');
create temporary table segunda_reivindicacao as
  select * from interno.entradas_para_reprocessar(1);
select is((select id from segunda_reivindicacao), :'entrada'::uuid, 'a rodada recupera a reivindicação vencida');
select isnt((select reivindicacao from segunda_reivindicacao), (select reivindicacao from primeira_reivindicacao),
  'a recuperação gera outro token');

select interno.marcar_entrada_webhook(:'entrada', 'processada', null, (select reivindicacao from primeira_reivindicacao));
select is((select estado from public.entrada_webhook where id = :'entrada'), 'processando',
  'o token antigo não sobrescreve a nova reivindicação');
select interno.marcar_entrada_webhook(:'entrada', 'erro', 'atraso do webhook');
select is((select estado from public.entrada_webhook where id = :'entrada'), 'processando',
  'a marcação sem token também não sobrescreve uma reivindicação');
select interno.marcar_entrada_webhook(:'entrada', 'processada', null, (select reivindicacao from segunda_reivindicacao));
select is((select estado from public.entrada_webhook where id = :'entrada'), 'processada', 'o token atual finaliza');
select ok((select reivindicacao is null and reivindicada_em is null and tentativas = 0
  from public.entrada_webhook where id = :'entrada'), 'a finalização libera a reivindicação sem somar falhas');

select * from finish();
rollback;
