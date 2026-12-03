-- F08 (revisão, item 1): cancelar o bolão com Pix informado e ainda não confirmado. O dinheiro pode
-- ter chegado (D-13.11): o pagamento vira pendência de verificação do organizador; se ele achar o
-- Pix no extrato, nasce a devolução pendente (X15). Pix divergente com valor recebido vira devolução
-- direto, sem duplicar a que o corte já tenha criado.
begin;
\ir _apoio/F08_cenarios.psql
select plan(11);

set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 18:00:00-03';

-- Bolão 1: 3 cotas pagas e 1 informada; cancela nas 2 h.
select pg_temp.bolao_fechavel(4, 3, 1, 2500) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select interno.fechar_bolao_servico(:'bolao');
select p.id as pag_informado from public.pagamento p where p.bolao_id = :'bolao' and p.estado = 'informado' \gset

set local cota.agora = '2026-12-30 19:00:00-03';
select testes.entrar_como(:'organizador');
select public.cancelar_bolao(:'bolao', 'Grupo desistiu', 'cancel-pix-01');

select is(
  jsonb_array_length(public.ler_fechamento(:'bolao') -> 'verificacoes_pendentes'),
  1,
  'organizador vê a pendência na leitura do fechamento cancelado'
);
select testes.sair();
select is(
  (select estado from public.pagamento where id = :'pag_informado'),
  'verificacao_pendente',
  'Pix informado vira pendência de verificação no cancelamento (D-13.11)'
);
select is(
  (select count(*) from public.evento_auditoria
    where bolao_id = :'bolao' and tipo = 'verificacao_pendente_aberta'
      and dados_publicaveis ->> 'pagamento_id' = :'pag_informado'),
  1::bigint,
  'um evento verificacao_pendente_aberta'
);
select is(
  (select count(*) from public.notificacao n
    where n.bolao_id = :'bolao' and n.tipo = 'verificacao_pendente'
      and n.destinatario_id = :'organizador'),
  1::bigint,
  'organizador avisado da verificação pendente'
);

-- Achei o Pix depois do cancelamento: devolução pendente que aparece em X15.
select testes.entrar_como(:'organizador');
select is(
  public.conciliar_pagamentos_manuais(
    :'bolao',
    jsonb_build_array(jsonb_build_object('pagamento_id', :'pag_informado', 'decisao', 'achei_pix')),
    'cancel-pix-achei-01'
  ) #>> '{itens,0,ok}',
  'true',
  'achei o Pix com o bolão cancelado'
);
select is(
  (select count(*)::int from jsonb_array_elements(public.ler_devolucoes(:'bolao')) d
    where d ->> 'tipo' = 'verificacao' and d ->> 'estado' = 'pendente'),
  1,
  'devolução do Pix achado aparece em X15'
);
select is(
  (select count(*)::int from jsonb_array_elements(public.ler_devolucoes(:'bolao'))),
  4,
  '3 cotas pagas + 1 Pix achado'
);
select testes.sair();

-- Bolão 2: Pix divergente com valor recebido, cancelado nas 2 h: devolução direta do valor recebido.
set local cota.agora = '2026-12-30 18:00:00-03';
select pg_temp.bolao_fechavel(4, 3, 1, 2500) as bolao2 \gset
select organizador_id as org2 from public.bolao where id = :'bolao2' \gset
select interno.fechar_bolao_servico(:'bolao2');
select p.id as pag_div from public.pagamento p where p.bolao_id = :'bolao2' and p.estado = 'informado' \gset
update public.pagamento set estado = 'divergente', valor_recebido_ct = 2000 where id = :'pag_div';

set local cota.agora = '2026-12-30 19:00:00-03';
select testes.entrar_como(:'org2');
select public.cancelar_bolao(:'bolao2', 'Grupo desistiu', 'cancel-pix-02');
select testes.sair();
select is(
  (select valor_ct from public.ajuste_cota
    where pagamento_id = :'pag_div' and tipo = 'devolucao_fora_do_jogo' and estado = 'pendente'),
  2000::bigint,
  'Pix divergente recebido vira devolução pendente do valor recebido'
);

-- Bolão 3: divergente que já ganhou devolução no corte; cancelar depois do corte não duplica.
set local cota.agora = '2026-12-30 18:00:00-03';
select pg_temp.bolao_fechavel(4, 3, 1, 2500) as bolao3 \gset
select organizador_id as org3 from public.bolao where id = :'bolao3' \gset
select interno.fechar_bolao_servico(:'bolao3');
select p.id as pag_div3 from public.pagamento p where p.bolao_id = :'bolao3' and p.estado = 'informado' \gset
update public.pagamento set estado = 'divergente', valor_recebido_ct = 2000 where id = :'pag_div3';
set local cota.agora = '2026-12-30 20:00:00-03';
select interno.finalizar_conciliacao(:'bolao3');
set local cota.agora = '2026-12-30 20:30:00-03';
select testes.entrar_como(:'org3');
select public.cancelar_bolao(:'bolao3', 'Grupo desistiu', 'cancel-pix-03');
select testes.sair();
select is(
  (select count(*) from public.ajuste_cota where pagamento_id = :'pag_div3'),
  1::bigint,
  'devolução do divergente não duplica quando o corte já criou'
);
select is(
  (select count(*) from public.evento_auditoria
    where bolao_id = :'bolao3' and tipo = 'devolucao_pendente'
      and dados_publicaveis ->> 'pagamento_id' = :'pag_div3'),
  1::bigint,
  'um evento devolucao_pendente para o divergente'
);

-- Repetir o cancelamento com a mesma chave não abre outra verificação.
select testes.entrar_como(:'organizador');
select public.cancelar_bolao(:'bolao', 'Grupo desistiu', 'cancel-pix-01');
select testes.sair();
select is(
  (select count(*) from public.evento_auditoria
    where bolao_id = :'bolao' and tipo = 'verificacao_pendente_aberta'),
  1::bigint,
  'retentativa com a mesma chave não repete a verificação'
);

select * from finish();
rollback;
