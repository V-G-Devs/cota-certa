-- F08.8: selo automático no selo_limite_em, zero jogos (D-13.3) e sem candidata final (Review Focus 2).
begin;
\ir _apoio/F08_cenarios.psql
select plan(8);

-- Bolão A: normal (4 cotas de 600 = 2.400 -> 4 jogos)
select pg_temp.bolao_fechavel(4, 4, 0, 600) as bolao \gset
-- Bolão B: orçamento 500 -> candidata final com 0 jogos
select pg_temp.bolao_fechavel(1, 1, 0, 500) as bolao_sem_jogos \gset
-- Bolão C: finalizado sem candidata final gravada
select pg_temp.bolao_fechavel(4, 4, 0, 600) as bolao_sem_candidata \gset

set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao');
select interno.fechar_bolao_servico(:'bolao_sem_jogos');
select interno.fechar_bolao_servico(:'bolao_sem_candidata');

set local cota.agora = '2026-12-30 20:00:00-03';
select interno.finalizar_conciliacao(:'bolao');
select interno.finalizar_conciliacao(:'bolao_sem_jogos');
select interno.finalizar_conciliacao(:'bolao_sem_candidata');

select pg_temp.lista_json_so6(4, 2400, 600) as lista4 \gset
select interno.montar_jogos(
  :'bolao', 'final', (select base_final_hash from public.fechamento where bolao_id = :'bolao'), :'lista4'::jsonb
);
select interno.montar_jogos(
  :'bolao_sem_jogos', 'final', (select base_final_hash from public.fechamento where bolao_id = :'bolao_sem_jogos'),
  '{"formato":"so6","custo_ct":0,"sobra_ct":500,"resumo":{"dezenas_sugeridas_usadas":0},"jogos":[]}'::jsonb
);

-- 1) Antes do limite não sela
set local cota.agora = '2026-12-30 21:59:00-03';
select is(interno.selar_vencidos(), 0, 'antes do limite não sela');

-- 2..7) No limite (22:00): A sela automaticamente, B não sela e registra evento/aviso uma vez, C abre alerta_montado
set local cota.agora = '2026-12-30 22:00:00-03';
select is(interno.selar_vencidos(), 1, 'sela 1 bolão no selo_limite_em');
select is(
  (select origem_selo from public.lista_jogos where bolao_id = :'bolao' and selada_em is not null),
  'automatico',
  'origem automática'
);
select is(
  (select estado from public.bolao where id = :'bolao_sem_jogos'),
  'fechado',
  'zero jogos não sela (D-13.3)'
);
select is(
  (select count(*) from public.evento_auditoria where bolao_id = :'bolao_sem_jogos' and tipo = 'selo_impossivel_sem_jogos'),
  1::bigint,
  'evento selo_impossivel_sem_jogos gravado uma vez'
);
select is(
  (select estado from public.bolao where id = :'bolao_sem_candidata'),
  'fechado',
  'test_selo_auto_sem_candidata_final_nao_sela'
);
select is(
  (select count(*) from public.ocorrencia where bolao_id = :'bolao_sem_candidata' and tipo = 'alerta_montado' and origem = 'sistema'),
  1::bigint,
  'alerta_montado aberto uma vez (F15.2)'
);

-- 8) Nova execução do job não duplica evento nem ocorrência
set local cota.agora = '2026-12-30 22:01:00-03';
select interno.selar_vencidos();
select ok(
  (select count(*) from public.evento_auditoria where bolao_id = :'bolao_sem_jogos' and tipo = 'selo_impossivel_sem_jogos') = 1
  and (select count(*) from public.ocorrencia where bolao_id = :'bolao_sem_candidata' and tipo = 'alerta_montado' and origem = 'sistema') = 1
  and (select count(*) from public.notificacao where bolao_id = :'bolao_sem_jogos' and tipo = 'selo_impossivel_sem_jogos') = 1,
  'retentativa do job não duplica evento, aviso nem alerta_montado'
);

select * from finish();
rollback;
