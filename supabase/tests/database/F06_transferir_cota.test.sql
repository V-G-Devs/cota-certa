-- F06.9: transferir_cota até o sorteio (D-13.30), revogando e reemitindo token e avisando os dois titulares.
begin;
\ir _apoio/F06_cenarios.psql
select plan(7);

select testes.bolao_aberto(10, 2500, 'FIRMA26') as bolao \gset
select testes.organizador(:'bolao') as organizador \gset
select testes.criar_usuario('+5511987650001', 'Ana Silva') as perfil_a \gset
select testes.criar_usuario('+5511987650002', 'Bruno Souza') as perfil_b \gset
select testes.criar_usuario('+5511987650003', 'Carla Coorg') as coorganizador \gset
select testes.dar_papel(:'bolao', :'coorganizador', 'coorganizador');

-- B pega cotas 1..6; A pega cotas 7 e 8
select testes.reservar(:'bolao', :'perfil_b', 6) as reserva_b \gset
select testes.reservar(:'bolao', :'perfil_a', 2) as reserva_a \gset

-- Confirma A (cotas 7 e 8 pagas)
select testes.entrar_como(:'perfil_a');
select public.informar_pagamento(:'reserva_a');
select testes.entrar_como(:'organizador');
select public.conciliar_pagamentos_manuais(
  :'bolao',
  jsonb_build_array(jsonb_build_object('reserva_id', :'reserva_a', 'decisao', 'confirmar')),
  'setup-t001'
);
select testes.sair();

-- Mesmo se max_por_pessoa = 6 e B já tem 6 cotas, transferência ignora o limite por pessoa (reconciliação item 22)
update public.bolao set max_por_pessoa = 6 where id = :'bolao';

select id as cota_7 from public.cota where bolao_id = :'bolao' and numero = 7 \gset
select id as cota_8 from public.cota where bolao_id = :'bolao' and numero = 8 \gset
select id as participante_b from public.participante where bolao_id = :'bolao' and perfil_id = :'perfil_b' \gset

select testes.entrar_como(:'organizador');
select is((public.transferir_cota(:'cota_7', :'participante_b', 'Ana passou para o Bruno', 'transf-0001')) ->> 'numero', '7', 'mantém o número e ignora max_por_pessoa');
select testes.sair();

select is((select titular_id from public.cota where id = :'cota_7'), :'participante_b'::uuid, 'novo titular');
select is((select count(*) from public.verificacao_cota where cota_id = :'cota_7' and revogado_em is null)::int, 1, 'um token válido');
select is((select count(*) from public.verificacao_cota where cota_id = :'cota_7' and revogado_em is not null)::int, 1, 'token antigo revogado');
select is((select count(*) from public.notificacao where tipo = 'cota_transferida')::int, 2, 'avisa os dois');

select testes.definir_estado(:'bolao', 'sorteado');
select testes.entrar_como(:'organizador');
select throws_ok(format('select public.transferir_cota(%L,%L,%L,%L)', :'cota_8', :'participante_b', 'x', 'transf-0002'), 'P0001', 'transferencia_encerrada', 'recusa após sorteado');
select testes.entrar_como(:'coorganizador');
select throws_ok(format('select public.transferir_cota(%L,%L,%L,%L)', :'cota_8', :'participante_b', 'x', 'transf-0003'), 'P0001', 'sem_permissao', 'co-organizador não transfere');

select * from finish();
rollback;
