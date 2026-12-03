-- F06 integração: fluxo ponta a ponta entre papéis reais (organizador, co-organizador, participantes)
-- exercitando preparo de Pix, troca de chave, ciência, informar, conciliar, transferir, desistir,
-- devolver, projeções de listar_pessoas e integridade da cadeia de auditoria.
begin;
\ir _apoio/F06_cenarios.psql
select plan(10);

select testes.bolao_aberto(10, 2500, 'FIRMA26', 'Bolão da Firma') as bolao \gset
select testes.organizador(:'bolao') as org \gset
select testes.criar_usuario('+5511987650011', 'Ana') as ana \gset
select testes.criar_usuario('+5511987650012', 'Bruno') as bruno \gset
select testes.criar_usuario('+5511987650013', 'Carla') as coorg \gset
select testes.dar_papel(:'bolao', :'coorg', 'coorganizador');

select testes.reservar(:'bolao', :'ana', 2) as res_ana \gset
select testes.reservar(:'bolao', :'bruno', 2) as res_bruno \gset

-- 1) Ana prepara Pix, organizador troca chave, Ana dá ciência e prepara Pix novo
select testes.entrar_servico();
select interno.preparar_pagamento(:'res_ana', :'ana', 'int-k1');
select testes.sair();

select testes.entrar_como(:'org');
select public.alterar_recebedor_pix(:'bolao', 'email', 'novo@bolao.com', 'Carlos A. Silva', 'conta nova', 'int-ch-001') as troca \gset
select testes.entrar_como(:'ana');
select public.confirmar_aviso_pix(:'bolao', (:'troca'::jsonb ->> 'versao_id')::uuid);
select public.informar_pagamento(:'res_ana');

-- 2) Organizador confirma Ana e Bruno (em dinheiro)
select testes.entrar_como(:'org');
select public.conciliar_pagamentos_manuais(
  :'bolao',
  jsonb_build_array(
    jsonb_build_object('reserva_id', :'res_ana', 'decisao', 'confirmar'),
    jsonb_build_object('reserva_id', :'res_bruno', 'decisao', 'confirmar', 'meio', 'dinheiro')
  ),
  'int-conc-001'
) as lote \gset
select is(:'lote'::jsonb #>> '{itens,0,estado}', 'confirmado', 'Ana confirmada');
select is(:'lote'::jsonb #>> '{itens,1,estado}', 'confirmado', 'Bruno confirmado em dinheiro');

-- 3) Transferência de 1 cota de Ana para Bruno
select testes.sair();
select id as cota_1 from public.cota where bolao_id = :'bolao' and numero = 1 \gset
select id as part_bruno from public.participante where bolao_id = :'bolao' and perfil_id = :'bruno' \gset
select testes.entrar_como(:'org');
select is((public.transferir_cota(:'cota_1', :'part_bruno', 'acerto entre amigos', 'int-tr-001')) ->> 'numero', '1', 'cota 1 transferida');

-- 4) Visão membro vs organizador (LGPD D-14.3)
select testes.entrar_como(:'coorg');
select is(public.listar_pessoas(:'bolao') ->> 'visao', 'membro', 'co-organizador vê visão membro');
select ok(public.listar_pessoas(:'bolao')::text !~ '98765', 'co-organizador não vê telefone');

-- 5) Bruno desiste da reserva original e organizador registra devolução integral
select testes.entrar_como(:'bruno');
select public.registrar_desistencia(:'res_bruno', 'imprevisto', 'int-des-001') as des \gset
select is((:'des'::jsonb ->> 'devolucao_pendente_ct')::bigint, 5000::bigint, 'devolução pendente de 5.000');
select testes.sair();
select id as ajuste_bruno from public.ajuste_cota where reserva_id = :'res_bruno' and tipo = 'desistencia' \gset
select testes.entrar_como(:'org');
select is((public.registrar_devolucao(:'ajuste_bruno', 5000, null, 'int-dev-001')) ->> 'estado', 'devolvido', 'devolução quitada');

-- 6) Bruno ainda mantém cota 1 (transferida), suas 2 cotas originais voltaram a livres
select testes.sair();
select is((select count(*) from public.cota where bolao_id = :'bolao' and titular_id = :'part_bruno' and estado = 'paga')::int, 1, 'Bruno mantém cota 1 transferida');
select is((select count(*) from public.cota where bolao_id = :'bolao' and estado = 'livre')::int, 8, 'cotas originais de Bruno voltaram a livres');

-- 7) Cadeia de auditoria íntegra do início ao fim
select is(interno.primeira_quebra_cadeia(:'bolao'), null, 'cadeia de auditoria íntegra após todo o fluxo F06');

select * from finish();
rollback;
