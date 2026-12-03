-- F11.5: agendamento da busca (deve_buscar_resultado, deve_alertar_sem_resultado) e lote de bolões para processar.
begin;
\ir _apoio/F11_cenarios.psql
select plan(10);

-- sorteio previsto (seed de dev) 2026-12-31 20:00 -03 = 2026-12-31T23:00:00Z
select ok(
  not interno.deve_buscar_resultado(testes.concurso(0), '2026-12-31T22:50:00Z'),
  'não busca antes de 5 min do sorteio previsto'
);

select ok(
  interno.deve_buscar_resultado(testes.concurso(0), '2026-12-31T23:01:00Z'),
  'busca a cada minuto nas primeiras 2 h'
);

select ok(
  not interno.deve_buscar_resultado(testes.concurso(0), '2027-01-01T01:07:00Z'),
  'após 2 h, ignora minutos fora do intervalo de 15 min'
);

select ok(
  interno.deve_buscar_resultado(testes.concurso(0), '2027-01-01T01:15:00Z'),
  'após 2 h, busca a cada 15 min'
);

select ok(
  not interno.deve_buscar_resultado(testes.concurso(0), '2027-01-03T23:01:00Z'),
  'para depois de 72 h'
);

select ok(
  not interno.deve_alertar_sem_resultado(testes.concurso(0), '2026-12-31T23:20:00Z'),
  'não alerta sem resultado antes de 30 min'
);

select ok(
  interno.deve_alertar_sem_resultado(testes.concurso(0), '2026-12-31T23:31:00Z'),
  'alerta após 30 min sem versão da API'
);

select testes.cenario_bolao('registrado', testes.jogos_virada(), '{1,2,3}') as id \gset b_
select testes.entrar_servico();
select interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,10,17,29,44,55}', '{}');

select is(
  (select count(*) from interno.boloes_para_processar() where bolao_id = :'b_id'),
  1::bigint,
  'bolão registrado entra na fila de processamento'
);

select testes.cenario_bolao('montado_nao_declarado', testes.jogos_virada(), '{}') as id \gset n_
select is(
  (select count(*) from interno.boloes_para_processar() where bolao_id = :'n_id'),
  0::bigint,
  'bolão com registro_nao_declarado_em fica fora da conferência'
);

select testes.sair();
select ok(
  exists (select 1 from cron.job where jobname = 'resultado_buscar')
  and exists (select 1 from cron.job where jobname = 'resultado_processar'),
  'jobs pg_cron resultado_buscar e resultado_processar agendados'
);

select * from finish();
rollback;
