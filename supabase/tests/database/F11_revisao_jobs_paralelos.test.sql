-- F11 (revisão), defeito: os jobs não podem despachar o mesmo trabalho duas vezes em paralelo.
begin;
\ir _apoio/F11_cenarios.psql
select plan(5);
select testes.cenario_bolao('registrado', testes.jogos_casos_8_3(), '{1}') as id \gset p_
select testes.entrar_servico();
select interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,10,17,29,44,55}', '{}');
select is((select count(*) from interno.reservar_processamento_resultado(50) where bolao_id = :'p_id'), 1::bigint,
  'paralelo: a primeira reserva leva o bolão');
select is((select count(*) from interno.reservar_processamento_resultado(50) where bolao_id = :'p_id'), 0::bigint,
  'paralelo: a segunda reserva no mesmo minuto não leva o mesmo bolão');
select is(array[interno.reservar_busca_resultado(testes.concurso(0)), interno.reservar_busca_resultado(testes.concurso(0))],
  array[true, false], 'paralelo: a busca do mesmo concurso não é despachada duas vezes ao mesmo tempo');

-- Edge que caiu no meio: passada a reserva, o mesmo trabalho volta a ser despachado.
select set_config('cota.ambiente', 'teste', true);
select set_config('cota.agora', (now() + interval '4 minutes')::text, true);
select is((select count(*) from interno.reservar_processamento_resultado(50) where bolao_id = :'p_id'), 1::bigint,
  'paralelo: reserva vencida volta ao lote (Edge que caiu no meio)');
select ok(interno.reservar_busca_resultado(testes.concurso(0)), 'paralelo: busca volta a ser despachada no minuto seguinte');

select * from finish();
rollback;
