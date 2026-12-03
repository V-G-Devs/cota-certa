-- F11 (revisão), defeito: a versão da API conferida como provisória e depois confirmada por duas pessoas
begin;
\ir _apoio/F11_cenarios.psql
select plan(6);
-- (mesmo resultado_id) precisa voltar ao processamento e levar o bolão a sorteado com avisos.
select testes.cenario_bolao('registrado', testes.jogos_casos_8_3(), '{1,2,3,5}') as id \gset b_
select testes.entrar_servico();
select (interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,10,17,29,44,55}', '{}')).id as id \gset api_
select interno.aplicar_resultado(:'b_id', :'api_id', testes.conferencia_esperada_8_3(:'b_id'));
select interno.confirmar_resultado(:'api_id', testes.operador('ana'), '{4,10,17,29,44,55}', '{}');
-- Foco: o mesmo operador confirmando duas vezes a versão da API não promove.
select throws_ok(format($$ select interno.confirmar_resultado(%L, testes.operador('ana'), '{4,10,17,29,44,55}', '{}') $$, :'api_id'),
  'P0001', 'operador_repetido', 'foco: mesmo operador duas vezes na versão da API');
select is((interno.confirmar_resultado(:'api_id', testes.operador('bia'), '{4,10,17,29,44,55}', '{}')).estado, 'oficial',
  'versão da API vira oficial com duas pessoas diferentes');
select is((select count(*) from interno.boloes_para_processar() where bolao_id = :'b_id'), 1::bigint,
  'oficial na mesma versão já conferida como provisória volta ao processamento');
select is(interno.aplicar_resultado(:'b_id', :'api_id', testes.conferencia_esperada_8_3(:'b_id')) ->> 'estado_bolao', 'sorteado',
  'aplicar o oficial da mesma versão leva o bolão a sorteado');
select testes.sair();
select is((select count(*) from public.notificacao where tipo = 'resultado_conferido' and bolao_id = :'b_id'),
  (select count(*) from testes.membros(:'b_id')),
  'oficial da mesma versão avisa cada membro uma vez');
select testes.entrar_servico();
select is((select count(*) from interno.boloes_para_processar() where bolao_id = :'b_id'), 0::bigint,
  'depois do oficial aplicado o bolão sai do lote');


select * from finish();
rollback;
