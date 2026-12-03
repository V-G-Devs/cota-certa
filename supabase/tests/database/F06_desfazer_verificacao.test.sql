-- F06.5: desfazer confirmação até conciliacao_ate (L-31, RF2) e pendências de verificação (D-13.11).
begin;
\ir _apoio/F06_cenarios.psql
select plan(8);

select testes.bolao_aberto(10, 2500, 'FIRMA26') as bolao \gset
select testes.organizador(:'bolao') as organizador \gset
select testes.criar_usuario('+5511987650001', 'Ana Silva') as perfil_a \gset
select testes.criar_usuario('+5511987650002', 'Bruno Souza') as perfil_b \gset
select testes.criar_usuario('+5511987650003', 'Carla Dias') as perfil_c \gset
select testes.criar_usuario('+5511987650004', 'Diego Lima') as perfil_d \gset

select testes.reservar(:'bolao', :'perfil_a', 2) as reserva \gset
select testes.reservar(:'bolao', :'perfil_b', 2) as reserva_paga \gset
select testes.reservar(:'bolao', :'perfil_c', 2) as reserva_verif \gset
select testes.reservar(:'bolao', :'perfil_d', 1) as reserva_verif_nao \gset

-- A e B confirmados
select testes.entrar_como(:'perfil_a');
select public.informar_pagamento(:'reserva');
select testes.entrar_como(:'perfil_b');
select public.informar_pagamento(:'reserva_paga');
select testes.entrar_como(:'organizador');
select public.conciliar_pagamentos_manuais(
  :'bolao',
  jsonb_build_array(
    jsonb_build_object('reserva_id', :'reserva', 'decisao', 'confirmar'),
    jsonb_build_object('reserva_id', :'reserva_paga', 'decisao', 'confirmar')
  ),
  'setup-0001'
);
select testes.sair();

-- C e D em verificacao_pendente (estado gravado pela F08)
insert into public.pagamento (bolao_id, reserva_id, meio, estado, valor_esperado_ct, informado_em)
values
  (:'bolao', :'reserva_verif', 'pix_chave', 'verificacao_pendente', 5000, now()),
  (:'bolao', :'reserva_verif_nao', 'pix_chave', 'verificacao_pendente', 2500, now());

-- Bolão fechado com prazo ainda aberto: desfaz A
select testes.fechar(:'bolao', conciliacao_ate => now() + interval '1 hour');
select testes.entrar_como(:'organizador');
select is(
  public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva', 'decisao', 'desfazer')), 'desf-0001') #>> '{itens,0,estado}',
  'informado',
  'desfaz dentro das 2h'
);
select testes.sair();
select is((select count(*) from public.cota where reserva_id = :'reserva' and estado = 'paga')::int, 0, 'cotas deixam de estar pagas');

-- Review Focus 2: um segundo depois de conciliacao_ate, não desfaz nem confirma
select testes.definir_conciliacao_ate(:'bolao', now() - interval '1 second');
select testes.entrar_como(:'organizador');
select is(
  public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva_paga', 'decisao', 'desfazer')), 'desf-0002') #>> '{itens,0,erro}',
  'prazo_desfazer_encerrado',
  'RF2: um segundo depois do corte, não desfaz'
);
select is(
  public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva', 'decisao', 'confirmar')), 'desf-0003') #>> '{itens,0,erro}',
  'prazo_conciliacao_encerrado',
  'RF2: nem confirma'
);

-- Depois do corte, pendência de verificação funciona (D-13.11)
select is(
  public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva_verif', 'decisao', 'achei_pix')), 'desf-0004') #>> '{itens,0,ok}',
  'true',
  'achei o Pix depois do corte'
);
select testes.sair();
select is(
  (select tipo || ':' || estado || ':' || valor_ct from public.ajuste_cota where reserva_id = :'reserva_verif'),
  'verificacao:pendente:5000',
  'devolução pendente de 5.000'
);

select testes.entrar_como(:'organizador');
select is(
  public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva_verif_nao', 'decisao', 'nao_encontrei')), 'desf-0005') #>> '{itens,0,estado}',
  'nao_localizado',
  'não encontrei em verificação vai para nao_localizado'
);
select testes.sair();
select is(
  (select count(*) from public.notificacao where destinatario_id = :'perfil_d' and tipo = 'pagamento_nao_localizado')::int,
  1,
  'titular avisado de nao_localizado'
);

select * from finish();
rollback;
