-- F06 revisão: desfazer só vale para reserva ativa e sem cota transferida. Desfazer a confirmação de
-- quem desistiu deixava cotas pagas sem alocação ativa; depois de transferir, tirava a cota do novo titular.
begin;
\ir _apoio/F06_cenarios.psql
select plan(4);

select testes.bolao_aberto(10, 2500, 'FIRMA26') as bolao \gset
select testes.organizador(:'bolao') as organizador \gset
select testes.criar_usuario('+5511987650001', 'Ana Silva') as perfil_a \gset
select testes.criar_usuario('+5511987650002', 'Bruno Souza') as perfil_b \gset
select testes.criar_usuario('+5511987650003', 'Carla Dias') as perfil_c \gset
select testes.reservar(:'bolao', :'perfil_a', 2) as reserva_a \gset
select testes.reservar(:'bolao', :'perfil_b', 1) as reserva_b \gset
select testes.reservar(:'bolao', :'perfil_c', 2) as reserva_c \gset
select id as part_b from public.participante where bolao_id = :'bolao' and perfil_id = :'perfil_b' \gset

select testes.entrar_como(:'organizador');
select public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(
  jsonb_build_object('reserva_id', :'reserva_a', 'decisao', 'confirmar'),
  jsonb_build_object('reserva_id', :'reserva_c', 'decisao', 'confirmar')), 'desr-0001');

-- Ana desiste com as cotas pagas: a devolução fica pendente; desfazer não pode mais mexer nisso.
select testes.entrar_como(:'perfil_a');
select public.registrar_desistencia(:'reserva_a', 'imprevisto', 'desr-0002');
select testes.entrar_como(:'organizador');
select is(public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(
  jsonb_build_object('reserva_id', :'reserva_a', 'decisao', 'desfazer')), 'desr-0003') #>> '{itens,0,erro}',
  'reserva_nao_ativa', 'desfazer recusa reserva desistente');
select testes.sair();
select is((select count(*) from public.pagamento_cota pc join public.pagamento p on p.id = pc.pagamento_id
            where p.reserva_id = :'reserva_a' and pc.ativo)::int, 2, 'alocações da desistente continuam ativas');

-- Uma cota de Carla vai para Bruno; desfazer a confirmação de Carla tiraria a cota paga de Bruno.
select id as cota_c from public.cota where reserva_id = :'reserva_c' order by numero limit 1 \gset
select testes.entrar_como(:'organizador');
select public.transferir_cota(:'cota_c', :'part_b', 'acerto entre amigos', 'desr-0004');
select is(public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(
  jsonb_build_object('reserva_id', :'reserva_c', 'decisao', 'desfazer')), 'desr-0005') #>> '{itens,0,erro}',
  'cota_transferida', 'desfazer recusa reserva com cota transferida');
select testes.sair();
select is((select estado from public.cota where id = :'cota_c'), 'paga', 'cota transferida continua paga');

select * from finish();
rollback;
