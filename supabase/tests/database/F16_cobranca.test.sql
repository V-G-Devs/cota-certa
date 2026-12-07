-- F16.5: cobrança externa registrada no pagamento e contexto do modo automático.
begin;
\ir _apoio/F16_cenarios.psql
select plan(15);

select testes.f16_beta(true);
select interno.habilitar_beta_abacatepay(:'carlos', true, 'convite beta');
select interno.guardar_conexao_abacatepay(:'carlos', 'dev', 'abc_dev_chave_falsa',
  'seg_falso_32_caracteres_no_minimo', true, 'organizador') as conexao \gset
select interno.ativar_conexao_abacatepay(:'conexao', 'webh_1');

select testes.reservar(:'b', :'bruno', 2) as reserva \gset
select (interno.preparar_pagamento(:'reserva', :'bruno', 'f16-k1') ->> 'pagamento_id') as pag \gset

-- Bolão simples: contexto diz simples.
select is((select modo from interno.contexto_cobranca(:'pag')), 'simples', 'modo simples sem conexão no recebedor');

-- Liga o automático: bolão automatico e chave vigente ligada à conexão.
update public.bolao set modo_pix = 'automatico' where id = :'b';
update public.chave_pix_historico set conexao_id = :'conexao'
 where bolao_id = :'b' and vigente_desde is not null and vigente_ate is null;
select is((select modo from interno.contexto_cobranca(:'pag')), 'automatico');
select is((select no_beta from interno.contexto_cobranca(:'pag')), true);
select is((select conexao_id from interno.contexto_cobranca(:'pag')), :'conexao'::uuid);
select is((select conexao_status from interno.contexto_cobranca(:'pag')), 'ativa');
select is((select valor_ct from interno.contexto_cobranca(:'pag')), 5000::bigint, 'duas cotas de R$ 25');
select is((select nome_recebedor from interno.contexto_cobranca(:'pag')), 'Carlos A. Silva');

-- Sem cobrança registrada, aparece em pagamentos_sem_cobranca (resposta perdida).
select is((select count(*) from interno.pagamentos_sem_cobranca(now() - interval '1 hour') where id = :'pag')::int, 1);

select lives_ok(format($$select interno.registrar_cobranca_externa(%L, 'pix_char_1', %L, now() + interval '48 min', 80)$$, :'pag', :'conexao'));
select lives_ok(format($$select interno.registrar_cobranca_externa(%L, 'pix_char_1', %L, now() + interval '48 min', 80)$$, :'pag', :'conexao'), 'idempotente');
select throws_ok(format($$select interno.registrar_cobranca_externa(%L, 'pix_char_2', %L, now(), 80)$$, :'pag', :'conexao'),
  'P0001', 'cobranca_ja_registrada');
select is((select meio || '/' || cobranca_ref || '/' || conta_ref || '/' || taxa_ct from public.pagamento where id = :'pag'),
  'pix_abacatepay/pix_char_1/' || :'conexao' || '/80', 'meio, referências e taxa gravados');
select is((select count(*) from interno.pagamentos_sem_cobranca(now() - interval '1 hour') where id = :'pag')::int, 0);
select is((select cobranca_ref from interno.contexto_cobranca(:'pag')), 'pix_char_1');
select is(public.servico_preparar_pagamento(:'reserva', (select auth_id from public.perfil where id = :'bruno'), 'f16-k1') ->> 'modo_pix',
  'automatico', 'a RPC da Edge diz o modo: só o automático abre conexão extra');

select * from finish();
rollback;
