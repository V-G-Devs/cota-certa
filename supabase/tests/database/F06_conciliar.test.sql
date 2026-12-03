-- F06.4: conciliar_pagamentos_manuais (confirmar, nao_encontrei, divergente, excesso, lote, papéis, idempotência).
begin;
\ir _apoio/F06_cenarios.psql
select plan(14);

select testes.bolao_aberto(10, 2500, 'FIRMA26') as bolao \gset
select testes.organizador(:'bolao') as organizador \gset
select testes.criar_usuario('+5511987650001', 'Ana Silva') as perfil_a \gset
select testes.criar_usuario('+5511987650002', 'Bruno Souza') as perfil_x \gset
select testes.criar_usuario('+5511987650003', 'Carla Dias') as perfil_y \gset
select testes.criar_usuario('+5511987650004', 'Diego Lima') as perfil_z \gset
select testes.criar_usuario('+5511987650005', 'Eva Coorg') as coorganizador \gset
select testes.dar_papel(:'bolao', :'coorganizador', 'coorganizador');

select testes.reservar(:'bolao', :'perfil_a', 2) as reserva \gset
select testes.reservar(:'bolao', :'perfil_x', 2) as reserva_x \gset
select testes.reservar(:'bolao', :'perfil_y', 2) as reserva_y \gset
select testes.reservar(:'bolao', :'perfil_z', 2) as reserva_z \gset

select expira_em as expira_y from public.reserva where id = :'reserva_y' \gset

select testes.entrar_como(:'perfil_a');
select public.informar_pagamento(:'reserva');
select testes.entrar_como(:'perfil_x');
select public.informar_pagamento(:'reserva_x');
select testes.entrar_como(:'perfil_y');
select public.informar_pagamento(:'reserva_y');
select testes.entrar_como(:'perfil_z');
select public.informar_pagamento(:'reserva_z');

select testes.entrar_como(:'organizador');
select is(
  public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva', 'decisao', 'confirmar')), 'conc-0001') #>> '{itens,0,estado}',
  'confirmado',
  'confirma'
);
select testes.sair();
select is((select count(*) from public.cota where reserva_id = :'reserva' and estado = 'paga')::int, 2, 'duas cotas pagas');

-- Review Focus 1: segunda confirmação devolve pagamento_ja_confirmado no item e nunca cria alocação dupla
select testes.entrar_como(:'organizador');
select is(
  public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva', 'decisao', 'confirmar')), 'conc-0002') #>> '{itens,0,erro}',
  'pagamento_ja_confirmado',
  'RF1: segunda confirmação recusada no item'
);
-- Idempotência: repetir conc-0001 devolve o resultado salvo
select is(
  public.conciliar_pagamentos_manuais(:'bolao', jsonb_build_array(jsonb_build_object('reserva_id', :'reserva', 'decisao', 'confirmar')), 'conc-0001') #>> '{itens,0,estado}',
  'confirmado',
  'mesma chave devolve resultado gravado'
);

-- Item ruim não derruba o lote
select is(
  public.conciliar_pagamentos_manuais(
    :'bolao',
    jsonb_build_array(
      jsonb_build_object('reserva_id', :'reserva_x', 'decisao', 'divergente'),
      jsonb_build_object('reserva_id', :'reserva_y', 'decisao', 'nao_encontrei')
    ),
    'conc-0003'
  ) #>> '{itens,0,erro}',
  'valor_recebido_obrigatorio',
  'item ruim não derruba o lote'
);
select testes.sair();
select is((select estado from public.pagamento where reserva_id = :'reserva_y' order by criado_em desc limit 1), 'aguardando', 'não encontrei volta a aguardando');
select is((select expira_em from public.reserva where id = :'reserva_y'), :'expira_y'::timestamptz, 'prazo original mantido (L-09)');

-- Divergente válido com valor e nota
select testes.entrar_como(:'organizador');
select is(
  public.conciliar_pagamentos_manuais(
    :'bolao',
    jsonb_build_array(jsonb_build_object('reserva_id', :'reserva_x', 'decisao', 'divergente', 'valor_recebido_ct', 4000, 'nota', 'faltam R$ 10')),
    'conc-0003b'
  ) #>> '{itens,0,estado}',
  'divergente',
  'marca divergente com valor e nota'
);

-- Pix de 5.100 numa reserva de 5.000: confirma e gera excesso de 100
select is(
  public.conciliar_pagamentos_manuais(
    :'bolao',
    jsonb_build_array(jsonb_build_object('reserva_id', :'reserva_z', 'decisao', 'confirmar', 'valor_recebido_ct', 5100)),
    'conc-0004'
  ) #>> '{itens,0,estado}',
  'confirmado',
  'confirma a maior'
);
select testes.sair();
select is((select valor_ct from public.ajuste_cota where tipo = 'excesso' and reserva_id = :'reserva_z'), 100::bigint, 'excesso pendente de 100');
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'regras_travadas')::int, 1, 'regras travam uma vez');

-- L-36: autodeclaração só para reserva do organizador
select testes.entrar_como(:'organizador');
select is(
  public.conciliar_pagamentos_manuais(
    :'bolao',
    jsonb_build_array(jsonb_build_object('reserva_id', :'reserva_y', 'decisao', 'confirmar', 'meio', 'autodeclarado')),
    'conc-0004b'
  ) #>> '{itens,0,erro}',
  'autodeclaracao_so_do_organizador',
  'autodeclarado recusado para terceiro (L-36)'
);

-- Co-organizador e participante recebem sem_permissao (RF4)
select testes.entrar_como(:'coorganizador');
select throws_ok(format('select public.conciliar_pagamentos_manuais(%L, %L, %L)', :'bolao', '[]', 'conc-0005'), 'P0001', 'sem_permissao', 'co-organizador não concilia');
select testes.entrar_como(:'perfil_a');
select throws_ok(format('select public.conciliar_pagamentos_manuais(%L, %L, %L)', :'bolao', '[]', 'conc-0006'), 'P0001', 'sem_permissao', 'RF4: participante não concilia');

select * from finish();
rollback;
