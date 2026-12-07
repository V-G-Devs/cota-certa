-- F16.9: reconciliação das cobranças do automático a cada 2 min, só com o beta ligado.
begin;
\ir _apoio/F16_cenarios.psql
select plan(12);

select ok(exists (select 1 from cron.job where jobname = 'reconciliar_cobrancas' and schedule = '*/2 * * * *' and active));
select ok((select command from cron.job where jobname = 'reconciliar_cobrancas') !~* '(eyJ|service_role|Bearer)',
  'sem token no comando do job');

select testes.f16_automatico(:'b') as conexao \gset
select testes.criar_usuario('+5569999991615', 'Ana Participante') as ana \gset
select testes.aceitar_documentos(:'ana');
select testes.f16_pagamento_auto(:'b', :'bruno', 2, 'pix_char_1') as pg1 \gset
select testes.f16_pagamento_auto(:'b', :'ana', 1, 'pix_char_2') as pg2 \gset
update public.pagamento set expira_em = now() - interval '1 hour' where id = :'pg2';

select is((select count(*) from interno.cobrancas_para_reconciliar(100))::int, 1, 'vencida há mais de 30 min fica de fora');
select is((select cobranca_ref || '/' || conexao_id from interno.cobrancas_para_reconciliar(100)),
  'pix_char_1/' || :'conexao');
select is((select entrada_recebida_em from interno.cobrancas_para_reconciliar(100)), null::timestamptz,
  'sem webhook, a reconciliação usa a hora da consulta');
select interno.registrar_entrada_webhook('abacatepay', 'dev', :'conexao', 'log_9', extensions.digest('z', 'sha256'),
  'transparent.completed', 'pix_char_1', '{}');
select ok((select entrada_recebida_em is not null from interno.cobrancas_para_reconciliar(100)),
  'com webhook anterior, vale o instante dele (L-75)');

-- Disparo: nada com o beta desligado; com ligado, chama a Edge com o token lido do Vault na hora.
select testes.f16_beta(false);
select is(interno.disparar_reconciliacao(), null::bigint, 'beta desligado não chama a Edge');
select testes.f16_beta(true);
select vault.create_secret('http://exemplo.invalid/functions/v1', 'url_funcoes') where not exists
  (select 1 from vault.secrets where name = 'url_funcoes');
select vault.create_secret('token-de-teste', 'token_servico') where not exists
  (select 1 from vault.secrets where name = 'token_servico');
select isnt(interno.disparar_reconciliacao(), null::bigint, 'beta ligado e trabalho pendente chama a Edge');
select is((select count(*) from net.http_request_queue where url like '%/reconciliar_cobrancas')::int, 1);

-- Desconectada com cobrança aberta guarda os segredos; quando a cobrança fecha, entra na limpeza.
select is((select count(*) from interno.conexoes_para_limpar())::int, 0);
select interno.desconectar_conexao_abacatepay(:'conexao', 'teste');
select is((select count(*) from interno.conexoes_para_limpar())::int, 0, 'cobrança aberta segura os segredos');
-- PGX-404: expirada segue segurando os segredos até o fim da janela de reconciliação (expira_em + 30 min).
update public.pagamento set estado = 'expirado', expira_em = now() - interval '31 minutes' where conta_ref = :'conexao';
select is((select webhook_ref from interno.conexoes_para_limpar() where id = :'conexao'), 'webh_1');

select * from finish();
rollback;
