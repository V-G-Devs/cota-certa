-- F06 revisão: a desistência só conta as cotas que ainda são do titular da reserva. Uma cota já
-- transferida (D-13.30) não entra na devolução e não volta a ficar livre quando a devolução é quitada.
begin;
\ir _apoio/F06_cenarios.psql
select plan(4);

select testes.bolao_aberto(10, 2500, 'FIRMA26') as bolao \gset
select testes.organizador(:'bolao') as organizador \gset
select testes.criar_usuario('+5511987650001', 'Ana Silva') as perfil_a \gset
select testes.criar_usuario('+5511987650002', 'Bruno Souza') as perfil_b \gset
select testes.reservar(:'bolao', :'perfil_a', 2) as reserva_a \gset
select testes.reservar(:'bolao', :'perfil_b', 1) as reserva_b \gset
select id as part_b from public.participante where bolao_id = :'bolao' and perfil_id = :'perfil_b' \gset

select testes.entrar_como(:'organizador');
select public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(
  jsonb_build_object('reserva_id', :'reserva_a', 'decisao', 'confirmar')), 'dtr-0001');
select testes.sair();
select id as cota_t from public.cota where reserva_id = :'reserva_a' order by numero limit 1 \gset
select id as cota_fica from public.cota where reserva_id = :'reserva_a' order by numero desc limit 1 \gset
select testes.entrar_como(:'organizador');
select public.transferir_cota(:'cota_t', :'part_b', 'Ana passou para o Bruno', 'dtr-0002');

select testes.entrar_como(:'perfil_a');
select is((public.registrar_desistencia(:'reserva_a', 'mudei de ideia', 'dtr-0003')) ->> 'devolucao_pendente_ct', '2500',
  'devolução só da cota que ainda é da Ana');
select testes.sair();
select id as ajuste_a from public.ajuste_cota where reserva_id = :'reserva_a' and tipo = 'desistencia' \gset

select testes.entrar_como(:'organizador');
select is((public.registrar_devolucao(:'ajuste_a', 2500, null, 'dtr-0004')) ->> 'estado', 'devolvido', 'devolução quitada');
select testes.sair();
select is((select estado || ':' || (titular_id = :'part_b')::text from public.cota where id = :'cota_t'), 'paga:true',
  'cota transferida continua paga e do Bruno');
select is((select estado from public.cota where id = :'cota_fica'), 'livre', 'a cota da Ana volta a ficar livre');

select * from finish();
rollback;
