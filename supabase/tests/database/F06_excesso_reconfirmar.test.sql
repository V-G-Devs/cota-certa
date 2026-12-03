-- F06 revisão: pagamento a maior confirmado, desfeito e confirmado de novo volta a ter o excesso
-- pendente (L-07). Antes, o ajuste cancelado pelo desfazer bloqueava o novo pela chave_fato.
begin;
\ir _apoio/F06_cenarios.psql
select plan(3);

select testes.bolao_aberto(10, 2500, 'FIRMA26') as bolao \gset
select testes.organizador(:'bolao') as organizador \gset
select testes.criar_usuario('+5511987650001', 'Ana Silva') as perfil_a \gset
select testes.reservar(:'bolao', :'perfil_a', 2) as reserva \gset

select testes.entrar_como(:'perfil_a');
select public.informar_pagamento(:'reserva');
select testes.entrar_como(:'organizador');
select public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(
  jsonb_build_object('reserva_id', :'reserva', 'decisao', 'confirmar', 'valor_recebido_ct', 5100)), 'exc-0001');
select public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(
  jsonb_build_object('reserva_id', :'reserva', 'decisao', 'desfazer')), 'exc-0002');
select testes.sair();
select is((select estado from public.ajuste_cota where reserva_id = :'reserva' and tipo = 'excesso'), 'cancelado',
  'desfazer cancela o excesso pendente');

select testes.entrar_como(:'organizador');
select is(public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(
  jsonb_build_object('reserva_id', :'reserva', 'decisao', 'confirmar', 'valor_recebido_ct', 5100)), 'exc-0003')
  #>> '{itens,0,estado}', 'confirmado', 'confirma de novo a maior');
select testes.sair();
select is((select count(*) from public.ajuste_cota
            where reserva_id = :'reserva' and tipo = 'excesso' and estado = 'pendente' and valor_ct = 100)::int,
  1, 'L-07: o excesso de 100 volta a ficar pendente');

select * from finish();
rollback;
