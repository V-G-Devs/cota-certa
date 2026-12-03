-- F08.7: conciliação após o corte usando interno.agora() (Review Focus 3: test_confirmar_apos_corte_recusa),
-- aceitando pagamento_id ou reserva_id e preservando a base final congelada.
begin;
\ir _apoio/F08_cenarios.psql
select plan(7);

-- Bolão com 36 pagas e 2 informadas -> fecha às 18:00, finaliza às 20:00 (2 verificacao_pendente)
select pg_temp.bolao_fechavel(38, 36, 2, 2500) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset

set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao');

set local cota.agora = '2026-12-30 20:00:00-03';
select interno.finalizar_conciliacao(:'bolao');

select id as p1 from public.pagamento where bolao_id = :'bolao' and estado = 'verificacao_pendente' order by id limit 1 \gset
select id as p2 from public.pagamento where bolao_id = :'bolao' and estado = 'verificacao_pendente' order by id offset 1 limit 1 \gset

set local cota.agora = '2026-12-30 20:30:00-03';
select testes.entrar_como(:'organizador');

-- Review Focus 3: confirmar depois do corte (cota.agora >= conciliacao_ate) é recusado
select is(
  public.conciliar_pagamentos_manuais(
    :'bolao',
    jsonb_build_array(jsonb_build_object('pagamento_id', :'p1', 'decisao', 'confirmar')),
    'f08-pos-corte-k1'
  ) #>> '{itens,0,erro}',
  'prazo_conciliacao_encerrado',
  'test_confirmar_apos_corte_recusa'
);

-- achei_pix via pagamento_id gera ajuste_cota pendente (D-13.11)
select is(
  public.conciliar_pagamentos_manuais(
    :'bolao',
    jsonb_build_array(jsonb_build_object('pagamento_id', :'p1', 'decisao', 'achei_pix')),
    'f08-pos-corte-k2'
  ) #>> '{itens,0,ok}',
  'true',
  'achei o Pix por pagamento_id'
);

select testes.sair();
select is(
  (select valor_ct from public.ajuste_cota where pagamento_id = :'p1'),
  2500::bigint,
  'achei_pix vira devolução pendente de 2.500 ct (D-13.11)'
);

-- nao_encontrei via pagamento_id marca pagamento como nao_localizado
select testes.entrar_como(:'organizador');
select is(
  public.conciliar_pagamentos_manuais(
    :'bolao',
    jsonb_build_array(jsonb_build_object('pagamento_id', :'p2', 'decisao', 'nao_encontrei')),
    'f08-pos-corte-k3'
  ) #>> '{itens,0,estado}',
  'nao_localizado',
  'não encontrei por pagamento_id'
);

select testes.sair();
select is(
  (select estado from public.pagamento where id = :'p2'),
  'nao_localizado',
  'pagamento p2 marcado nao_localizado'
);

select is(
  (select count(*) from public.cota_elegivel ce join public.fechamento f on f.id = ce.fechamento_id where f.bolao_id = :'bolao'),
  36::bigint,
  'base final não reabre após o corte'
);

select is(
  interno.primeira_quebra_cadeia(:'bolao'),
  null,
  'cadeia de auditoria íntegra'
);

select * from finish();
rollback;
