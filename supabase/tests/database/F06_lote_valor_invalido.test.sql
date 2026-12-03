-- F06 revisão: valor negativo num item vira erro do item (campo_invalido) e não derruba o lote inteiro;
-- valor fracionário é recusado no comando inteiro antes de qualquer efeito (dinheiro só em centavos).
begin;
\ir _apoio/F06_cenarios.psql
select plan(4);

select testes.bolao_aberto(10, 2500, 'FIRMA26') as bolao \gset
select testes.organizador(:'bolao') as organizador \gset
select testes.criar_usuario('+5511987650001', 'Ana Silva') as perfil_a \gset
select testes.criar_usuario('+5511987650002', 'Bruno Souza') as perfil_b \gset
select testes.reservar(:'bolao', :'perfil_a', 2) as reserva_a \gset
select testes.reservar(:'bolao', :'perfil_b', 2) as reserva_b \gset

select testes.entrar_como(:'perfil_a');
select public.informar_pagamento(:'reserva_a');
select testes.entrar_como(:'organizador');
select throws_ok(format('select public.conciliar_pagamentos_manuais(%L, %L, %L)', :'bolao',
  jsonb_build_array(jsonb_build_object('reserva_id', :'reserva_a', 'decisao', 'confirmar', 'valor_recebido_ct', 5000.5)),
  'lval-0000'), 'P0001', 'jcs_valor_invalido', 'valor fracionário recusa o comando');
select public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(
  jsonb_build_object('reserva_id', :'reserva_a', 'decisao', 'divergente', 'valor_recebido_ct', -10),
  jsonb_build_object('reserva_id', :'reserva_b', 'decisao', 'confirmar')), 'lval-0001') as lote \gset
select testes.sair();
select is(:'lote'::jsonb #>> '{itens,0,erro}', 'campo_invalido', 'valor negativo é erro do item');
select is(:'lote'::jsonb #>> '{itens,1,estado}', 'confirmado', 'o resto do lote segue');
select is((select estado from public.pagamento where reserva_id = :'reserva_a'), 'informado',
  'o item inválido não mexe no pagamento');

select * from finish();
rollback;
