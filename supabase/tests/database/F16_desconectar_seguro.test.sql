-- PGX-404: cobranças na janela de reconciliação preservam os segredos e a limpeza pode ser repetida.
begin;
\ir _apoio/F16_cenarios.psql
select plan(20);

select testes.f16_automatico(:'b') as conexao \gset
select testes.f16_pagamento_auto(:'b', :'bruno', 1, 'pix_pgx404') as pagamento \gset

update public.pagamento set estado = 'informado', informado_em = now() where id = :'pagamento';
select is(interno.cobrancas_abertas_conexao(:'conexao'), 1, 'informada mantém a conexão');
update public.pagamento set estado = 'verificacao_pendente' where id = :'pagamento';
select is(interno.cobrancas_abertas_conexao(:'conexao'), 1, 'verificação pendente mantém a conexão');
update public.pagamento set estado = 'expirado', expira_em = now() - interval '29 minutes'
 where id = :'pagamento';
select is(interno.cobrancas_abertas_conexao(:'conexao'), 1, 'expirada dentro da janela mantém a conexão');
update public.pagamento set estado = 'cancelado' where id = :'pagamento';

select testes.entrar_servico();
select is(interno.desconectar_conexao_abacatepay(:'conexao', 'organizador'), 1,
  'cancelada dentro da janela também conta ao desconectar');
select is((select count(*)::int from interno.cobrancas_para_reconciliar(100)
            where pagamento_id = :'pagamento'), 1, 'a cobrança cancelada segue na reconciliação');
select is((select count(*)::int from interno.conexoes_para_limpar() where id = :'conexao'), 0,
  'a limpeza aguarda a reconciliação');
select is(interno.apagar_segredos_conexao(:'conexao', 'webh_1'), false,
  'a conclusão revalida se a cobrança ainda precisa dos segredos');
select testes.sair();

update public.pagamento set expira_em = now() - interval '30 minutes' where id = :'pagamento';
select is(interno.cobrancas_abertas_conexao(:'conexao'), 0, 'limite de 30 minutos é exclusivo');
select is((select count(*)::int from interno.cobrancas_para_reconciliar(100)
            where pagamento_id = :'pagamento'), 0, 'o mesmo limite vale na reconciliação');

-- Uma cobrança com devolução por duplicidade registrada já foi reconciliada.
update public.pagamento set expira_em = now() where id = :'pagamento';
insert into public.ajuste_cota (bolao_id, pagamento_id, tipo, valor_ct, estado, chave_fato)
values (:'b', :'pagamento', 'fora_do_jogo', 2500, 'pendente', 'duplicado:' || :'pagamento');
select is(interno.cobrancas_abertas_conexao(:'conexao'), 0, 'duplicidade tratada não bloqueia a limpeza');
select is((select count(*)::int from interno.cobrancas_para_reconciliar(100)
            where pagamento_id = :'pagamento'), 0, 'duplicidade tratada sai da reconciliação');

select is((select webhook_ref from interno.conexoes_para_limpar() where id = :'conexao'), 'webh_1',
  'conexão pendente fica elegível');
select is((select count(*)::int from interno.ler_segredos_conexao(:'conexao')), 1,
  'a chave permanece disponível após uma rodada sem confirmação do provedor');
select is(interno.apagar_segredos_conexao(:'conexao', null), false,
  'referência diferente da atual não permite concluir');
select is(interno.apagar_segredos_conexao(:'conexao', 'webh_1'), true,
  'confirmação da remoção conclui a limpeza');
select is((select count(*)::int from vault.secrets where name like 'abacatepay:' || :'conexao' || ':%'),
  0, 'a conclusão apaga os dois segredos do Vault');
select is(interno.apagar_segredos_conexao(:'conexao', 'webh_1'), false, 'a conclusão é idempotente');
select is((select count(*)::int from interno.conexoes_para_limpar() where id = :'conexao'), 0,
  'conexão concluída sai das próximas rodadas');

select interno.guardar_conexao_abacatepay(:'carlos', 'dev', 'abc_dev_chave_falsa',
  'seg_falso_32_caracteres_no_minimo', true, 'organizador') as sem_webhook \gset
select interno.desconectar_conexao_abacatepay(:'sem_webhook', 'falha_ao_conectar');
select is((select count(*)::int from interno.ler_segredos_conexao(:'sem_webhook')), 1,
  'desconexão com zero cobranças não apaga os segredos');
select is(interno.apagar_segredos_conexao(:'sem_webhook', null), true,
  'uma conexão sem webhook também tem conclusão explícita');

select * from finish();
rollback;
