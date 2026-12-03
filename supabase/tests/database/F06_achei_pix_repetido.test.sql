-- F06 revisão: "Achei o Pix" repetido (outro toque, outra chave de comando) não duplica o evento
-- devolucao_pendente na cadeia de auditoria nem o ajuste; devolve o mesmo resultado.
begin;
\ir _apoio/F06_cenarios.psql
select plan(5);

select testes.bolao_aberto(10, 2500, 'FIRMA26') as bolao \gset
select testes.organizador(:'bolao') as organizador \gset
select testes.criar_usuario('+5511987650003', 'Carla Dias') as perfil_c \gset
select testes.reservar(:'bolao', :'perfil_c', 2) as reserva \gset

-- pagamento em verificacao_pendente (estado gravado pela F08) e corte já passado
insert into public.pagamento (bolao_id, reserva_id, meio, estado, valor_esperado_ct, informado_em)
values (:'bolao', :'reserva', 'pix_chave', 'verificacao_pendente', 5000, now());
select testes.fechar(:'bolao', conciliacao_ate => now() - interval '1 minute');

select testes.entrar_como(:'organizador');
select is(public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(
  jsonb_build_object('reserva_id', :'reserva', 'decisao', 'achei_pix')), 'achei-0001') #>> '{itens,0,ok}',
  'true', 'achei o Pix');
select is(public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(
  jsonb_build_object('reserva_id', :'reserva', 'decisao', 'achei_pix')), 'achei-0002') #>> '{itens,0,estado}',
  'verificacao_pendente', 'repetir com outra chave devolve o mesmo resultado');
select testes.sair();

select is((select count(*) from public.evento_auditoria
            where bolao_id = :'bolao' and tipo = 'devolucao_pendente')::int, 1, 'um só evento devolucao_pendente');
select is((select count(*) from public.ajuste_cota where reserva_id = :'reserva' and tipo = 'verificacao')::int, 1,
  'um só ajuste');
select is(interno.primeira_quebra_cadeia(:'bolao'), null, 'cadeia de auditoria íntegra');

select * from finish();
rollback;
