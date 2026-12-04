begin;
\ir _apoio/F15_cenarios.psql
\ir _apoio/F08_cenarios.psql
select plan(10);
set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 17:30:00-03';

select pg_temp.bolao_fechavel(4, 0, 0, 600) as aberto \gset
select pg_temp.bolao_fechavel(6, 4, 2, 600) as fechado \gset
select testes.criar_bolao(:'carlos', 'rascunho', 'Rascunho suspenso') as rascunho \gset
select organizador_id as org from public.bolao where id = :'fechado' \gset
update public.bolao set fecha_em = greatest(fecha_em, now() + interval '1 day'),
  conciliacao_ate = greatest(fecha_em, now() + interval '1 day') + interval '2 hours',
  selo_limite_em = greatest(fecha_em, now() + interval '1 day') + interval '4 hours' where id = :'aberto';
select codigo as convite from public.convite where bolao_id = :'aberto' \gset
select reserva_id as reserva_confirmar from public.pagamento where bolao_id = :'fechado' and estado = 'informado' order by id limit 1 \gset
select interno.abrir_ocorrencia_sistema(:'aberto','registro_nao_declarado','normal','{}') as o1 \gset
select interno.abrir_ocorrencia_sistema(:'fechado','registro_nao_declarado','normal','{}') as o2 \gset
select interno.abrir_ocorrencia_sistema(:'b','registro_nao_declarado','normal','{}') as o3 \gset
insert into public.suspensao (ocorrencia_id, alvo_tipo, alvo_id, acoes_bloqueadas, motivo, autor_id, vigente_desde)
values
  (:'o1', 'bolao', :'aberto', array['convite', 'reserva'], 'Teste', :'gava', interno.agora()),
  (:'o3', 'organizador', :'carlos', array['criar_bolao', 'publicar_bolao'], 'Teste', :'gava', interno.agora());
select testes.aceitar_documentos(:'bruno');

select throws_ok(format($$select interno.exigir_sem_suspensao(%L,%L)$$, :'bruno', :'aberto'), 'P0001', 'bolao_suspenso');
select throws_ok(format($$select interno.exigir_sem_suspensao(%L,null)$$, :'carlos'), 'P0001', 'organizador_suspenso');
select throws_ok(format($$select interno.exigir_sem_suspensao(%L,%L)$$, :'carlos', :'rascunho'), 'P0001', 'organizador_suspenso');
select testes.entrar_como(:'bruno');
select throws_ok(format($$select public.reservar_cotas(%L,1,'Bruno',null,true,1,'reserva-suspensa')$$, :'convite'),
  'P0001','bolao_suspenso','suspensão impede reserva pelo convite');
select throws_ok(format($$select public.entrar_fila(%L,1,'Bruno',true,1)$$, :'convite'),
  'P0001','bolao_suspenso','suspensão impede entrada na fila');
select testes.sair();

set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'fechado');
set local cota.agora = '2026-12-30 18:30:00-03';
insert into public.suspensao (ocorrencia_id, alvo_tipo, alvo_id, acoes_bloqueadas, motivo, autor_id, vigente_desde)
values (:'o2', 'bolao', :'fechado', array['convite', 'reserva'], 'Teste', :'gava', interno.agora());
select lives_ok(format($$select interno.exigir_sem_suspensao(%L,%L)$$, :'org', :'fechado'), 'fechado mantém obrigações');
select testes.entrar_como(:'org');
select is(public.conciliar_pagamentos_manuais(:'fechado',
  jsonb_build_array(jsonb_build_object('reserva_id', :'reserva_confirmar', 'decisao', 'confirmar')),
  'confirma-suspenso') #>> '{itens,0,estado}', 'confirmado', 'conciliação durante as duas horas');
select testes.sair();

set local cota.agora = '2026-12-30 20:00:00-03';
select is((interno.finalizar_conciliacao(:'fechado')).orcamento_ct, 3000::bigint, 'finaliza conciliação');
select id as pagamento_tardio from public.pagamento where bolao_id = :'fechado' and estado = 'verificacao_pendente' \gset
select testes.entrar_como(:'org');
select public.conciliar_pagamentos_manuais(:'fechado',
  jsonb_build_array(jsonb_build_object('pagamento_id', :'pagamento_tardio', 'decisao', 'achei_pix')),
  'verifica-suspenso');
select testes.sair();
select id as ajuste from public.ajuste_cota where pagamento_id = :'pagamento_tardio' and tipo = 'verificacao' \gset
select testes.entrar_como(:'org');
select is(public.registrar_devolucao(:'ajuste',600,null,'devolve-suspenso')->>'estado', 'devolvido', 'devolução segue');
select testes.sair();

select interno.montar_jogos(:'fechado', 'final',
  (select base_final_hash from public.fechamento where bolao_id = :'fechado'), pg_temp.lista_json_so6(5, 3000, 600));
set local cota.agora = '2026-12-30 22:00:00-03';
select is(interno.selar_vencidos(), 1, 'selo automático segue no limite');
select * from finish();
rollback;
