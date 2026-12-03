-- F06.8: registrar_desistencia (antes do fechamento; recusa depois — D-13.30) e registrar_devolucao (RF5).
begin;
\ir _apoio/F06_cenarios.psql
select plan(10);

select testes.bolao_aberto(10, 2500, 'FIRMA26') as bolao \gset
select testes.organizador(:'bolao') as organizador \gset
select testes.criar_usuario('+5511987650001', 'Ana Silva') as perfil_a \gset
select testes.criar_usuario('+5511987650002', 'Bruno Souza') as perfil_b \gset
select testes.criar_usuario('+5511987650003', 'Carla Dias') as perfil_c \gset

select testes.reservar(:'bolao', :'perfil_a', 2) as reserva \gset
select testes.reservar(:'bolao', :'perfil_b', 2) as reserva_b \gset
select testes.reservar(:'bolao', :'perfil_c', 1) as reserva_c \gset

-- A tem 2 cotas pagas (5.000)
select testes.entrar_como(:'perfil_a');
select public.informar_pagamento(:'reserva');
select testes.entrar_como(:'organizador');
select public.conciliar_pagamentos_manuais(
  :'bolao',
  jsonb_build_array(jsonb_build_object('reserva_id', :'reserva', 'decisao', 'confirmar')),
  'setup-d001'
);

-- A desiste -> gera devolução pendente de 5.000; cotas só liberam após devolução
select testes.entrar_como(:'perfil_a');
select is((public.registrar_desistencia(:'reserva', 'mudei de ideia', 'desist-0001')) ->> 'devolucao_pendente_ct', '5000', 'devolução pendente de 5.000');

-- B desiste sem pagamento -> cotas livres na hora
select testes.entrar_como(:'perfil_b');
select lives_ok(format('select public.registrar_desistencia(%L,%L,%L)', :'reserva_b', 'x', 'desist-0002'), 'desiste sem pagamento');
select testes.sair();
select is((select count(*) from public.cota where reserva_id = :'reserva_b')::int, 0, 'cotas de B livres na hora');
select is((select count(*) from public.cota where reserva_id = :'reserva' and estado = 'paga')::int, 2, 'cotas pagas de A aguardam devolução');

select id as ajuste_a from public.ajuste_cota where reserva_id = :'reserva' and tipo = 'desistencia' \gset

-- RF5: devolução parcial, repetição com mesma chave não duplica, não excede o devido
select testes.entrar_como(:'organizador');
select is((public.registrar_devolucao(:'ajuste_a', 3000, null, 'devol-0001')) ->> 'estado', 'parcial', 'devolução parcial');
select is((public.registrar_devolucao(:'ajuste_a', 3000, null, 'devol-0001')) ->> 'valor_devolvido_ct', '3000', 'RF5: mesma chave não duplica');
select throws_ok(format('select public.registrar_devolucao(%L, 2001, null, %L)', :'ajuste_a', 'devol-0002'), 'P0001', 'valor_excede_devido', 'RF5: nunca passa do devido');
select is((public.registrar_devolucao(:'ajuste_a', 2000, null, 'devol-0003')) ->> 'estado', 'devolvido', 'quitado');
select testes.sair();

select is((select count(*) from public.cota where reserva_id = :'reserva')::int, 0, 'cotas pagas livres só depois da devolução');

-- Reconciliação item 22 / D-13.30: desistência depois do fechamento é recusada
select testes.fechar(:'bolao');
select testes.entrar_como(:'perfil_c');
select throws_ok(format('select public.registrar_desistencia(%L,%L,%L)', :'reserva_c', 'tarde', 'desist-0003'), 'P0001', 'desistencia_apos_fechamento', 'recusa desistência após fechamento');
select testes.sair();

select * from finish();
rollback;
