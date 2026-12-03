-- F06.10: listar_pessoas por papel (D-14.3, RF3 chave antiga) e gerar_texto_lembrete (D05).
begin;
\ir _apoio/F06_cenarios.psql
select plan(8);

select testes.bolao_aberto(10, 2500, 'FIRMA26', 'Bolão da Firma') as bolao \gset
select testes.organizador(:'bolao') as organizador \gset
select testes.criar_usuario('+5511987650001', 'Ana') as perfil_a \gset
select testes.criar_usuario('+5511987650002', 'Bruno') as perfil_b \gset
select testes.criar_usuario('+5511987650003', 'Carla') as perfil_c \gset
select testes.criar_usuario('+5511987650004', 'Eva') as coorganizador \gset
select testes.criar_usuario('+5511987650005', 'Fora') as estranho \gset
select testes.dar_papel(:'bolao', :'coorganizador', 'coorganizador');

select testes.reservar(:'bolao', :'perfil_a', 2) as reserva_a \gset
select testes.reservar(:'bolao', :'perfil_b', 1) as reserva_b \gset
select testes.reservar(:'bolao', :'perfil_c', 2) as reserva_c \gset

-- C prepara Pix na chave antiga, depois organizador troca chave, C informa pagamento
select testes.entrar_servico();
select interno.preparar_pagamento(:'reserva_c', :'perfil_c', 'lp-k1');
select testes.sair();
select testes.trocar_chave(:'bolao', 'email', 'carlos@email.com');

select testes.entrar_como(:'perfil_a');
select public.informar_pagamento(:'reserva_a');
select testes.entrar_como(:'perfil_b');
select public.informar_pagamento(:'reserva_b');
select testes.entrar_como(:'perfil_c');
select public.informar_pagamento(:'reserva_c');

-- Confirma Ana (2) e Bruno (1); Carla fica como informado com tentativa na chave antiga
select testes.entrar_como(:'organizador');
select public.conciliar_pagamentos_manuais(
  :'bolao',
  jsonb_build_array(
    jsonb_build_object('reserva_id', :'reserva_a', 'decisao', 'confirmar'),
    jsonb_build_object('reserva_id', :'reserva_b', 'decisao', 'confirmar')
  ),
  'lp-conc-001'
);

-- Organizador vê telefone (primeiro da lista é informado = Carla, +5511987650003; ou verificamos presença de +5511987650001)
select ok(
  (public.listar_pessoas(:'bolao') -> 'pessoas') @? '$[*] ? (@.telefone == "+5511987650001")',
  'organizador vê telefone (D-14.3)'
);
select is(
  jsonb_array_length(public.listar_pessoas(:'bolao', 'informados') -> 'pessoas'),
  1,
  'filtro informados'
);
select is(
  (public.listar_pessoas(:'bolao') -> 'pessoas') @? '$[*] ? (@.possivel_chave_antiga == true && @.mascara_chave_antiga == "(11) *****-4321")',
  true,
  'RF3: marca chave antiga com máscara da F04'
);
select is(
  public.gerar_texto_lembrete(:'bolao', true),
  '3 de 10 cotas pagas no Bolão da Firma. Faltam 7 cotas e fecha em 30/12 às 18:00. Já pagaram: Ana (2), Bruno (1). Reserve ou acompanhe: https://cotacerta.app/b/FIRMA26',
  'texto com pagos'
);
select is(
  public.gerar_texto_lembrete(:'bolao', false),
  '3 de 10 cotas pagas no Bolão da Firma. Faltam 7 cotas e fecha em 30/12 às 18:00. Reserve ou acompanhe: https://cotacerta.app/b/FIRMA26',
  'texto padrão sem listar pagos'
);

-- Co-organizador não vê telefone (D-14.3)
select testes.entrar_como(:'coorganizador');
select ok(public.listar_pessoas(:'bolao')::text !~ 'telefone', 'co-organizador sem telefone (D-14.3)');

-- Participante vê só pagos
select testes.entrar_como(:'perfil_c');
select is(
  public.listar_pessoas(:'bolao') -> 'pagos',
  '[{"nome_curto":"Ana","cotas_pagas":2},{"nome_curto":"Bruno","cotas_pagas":1}]'::jsonb,
  'membro vê só pagos'
);

-- Estranho recebe sem_permissao
select testes.entrar_como(:'estranho');
select throws_ok(format('select public.listar_pessoas(%L)', :'bolao'), 'P0001', 'sem_permissao', 'não membro recusado');

select * from finish();
rollback;
