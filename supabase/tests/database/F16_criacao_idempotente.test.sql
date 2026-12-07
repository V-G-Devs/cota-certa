-- F16, E4/S4-B: só uma chamada reserva a criação e a desconexão consegue enxergá-la.
begin;
\ir _apoio/F16_cenarios.psql
select plan(13);

select testes.f16_automatico(:'b') as conexao \gset
select testes.reservar(:'b', :'bruno', 2) as reserva \gset
select (interno.preparar_pagamento(:'reserva', :'bruno', 'f16-criacao-idempotente') ->> 'pagamento_id') as pag \gset

select ok(not has_function_privilege('authenticated', 'interno.reservar_criacao_cobranca(uuid,uuid)', 'EXECUTE'),
  'usuário autenticado não pode reservar diretamente');
select ok(not has_function_privilege('anon', 'interno.criacoes_em_andamento_conexao(uuid)', 'EXECUTE'),
  'usuário anônimo não pode consultar as criações');
select ok(has_function_privilege('service_role', 'interno.reservar_criacao_cobranca(uuid,uuid)', 'EXECUTE'),
  'a Edge pode reservar');
select is(interno.criacoes_em_andamento_conexao(:'conexao'), 0, 'sem tentativa antes da reserva');
select is(interno.reservar_criacao_cobranca(:'pag', '00000000-0000-0000-0000-000000000000'),
  'conexao_inativa', 'não reserva com uma conexão diferente');
update public.conexao_abacatepay set status = 'erro' where id = :'conexao';
select is(interno.reservar_criacao_cobranca(:'pag', :'conexao'), 'conexao_inativa', 'conexão desativada recusa nova reserva');
update public.conexao_abacatepay set status = 'ativa' where id = :'conexao';
select is(interno.reservar_criacao_cobranca(:'pag', :'conexao'), 'reservada', 'primeira chamada reserva');
select is(interno.reservar_criacao_cobranca(:'pag', :'conexao'), 'ocupada', 'segunda chamada só recupera');
select is(interno.criacoes_em_andamento_conexao(:'conexao'), 1, 'criação ainda sem cobranca_ref conta para a desconexão');
select is(interno.criacoes_em_andamento_conexao('00000000-0000-0000-0000-000000000000'), 0,
  'criação pertence à conexão do pagamento');

select expira_em as validade from public.pagamento where id = :'pag' \gset
update public.pagamento set expira_em = now() - interval '31 minutes' where id = :'pag';
select is(interno.criacoes_em_andamento_conexao(:'conexao'), 0, 'reserva antiga libera a limpeza depois da janela de reconciliação');
update public.pagamento set expira_em = :'validade' where id = :'pag';

select interno.registrar_cobranca_externa(:'pag', 'pix_criacao_teste', :'conexao', now() + interval '30 minutes', 80);
select is(interno.criacoes_em_andamento_conexao(:'conexao'), 0, 'registro encerra a criação pendente');
select is(interno.reservar_criacao_cobranca(:'pag', :'conexao'), 'ocupada', 'pagamento registrado continua protegido');

select * from finish();
rollback;
