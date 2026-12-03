-- F11 (revisão), defeito: repetir "Confirmar" depois de uma falha de rede (mesma chave de ação) devolve o
-- mesmo resultado da primeira confirmação, sem gravar outra; o mesmo operador com OUTRA ação continua
-- recusado (operador_repetido). Mesmo padrão de chave reenviada das F06/F08.
begin;
\ir _apoio/F11_cenarios.psql
select plan(9);
select testes.entrar_servico();

-- versão da API: ana confirma (1ª de 2) e a resposta se perde
select (interno.propor_resultado(testes.concurso(9104), 'api_caixa', '{1,2,3,4,5,6}', '{}')).id as id \gset r_
select is((interno.confirmar_resultado(:'r_id', testes.operador('ana'), '{1,2,3,4,5,6}', '{}', 'conf-ana-000001')).estado,
  'provisorio', 'primeira confirmação da ana');
select is((interno.confirmar_resultado(:'r_id', testes.operador('ana'), '{1,2,3,4,5,6}', '{}', 'conf-ana-000001')).estado,
  'provisorio', 'reenvio com a mesma chave devolve o mesmo resultado, sem erro');
select throws_ok(format($$ select interno.confirmar_resultado(%L, testes.operador('ana'), '{1,2,3,4,5,6}', '{}', 'conf-ana-000002') $$, :'r_id'),
  'P0001', 'operador_repetido', 'o mesmo operador com outra ação continua recusado');
select throws_ok(format($$ select interno.confirmar_resultado(%L, testes.operador('ana'), '{1,2,3,4,5,6}', '{}') $$, :'r_id'),
  'P0001', 'operador_repetido', 'sem chave, o mesmo operador continua recusado');
select throws_ok(format($$ select interno.confirmar_resultado(%L, testes.operador('ana'), '{1,2,3,4,5,7}', '{}', 'conf-ana-000001') $$, :'r_id'),
  'P0001', 'idempotencia_conflito', 'mesma chave com outra entrada é conflito');

-- bia confirma e torna oficial; o reenvio da bia depois da promoção devolve o oficial, não versao_desatualizada
select is((interno.confirmar_resultado(:'r_id', testes.operador('bia'), '{1,2,3,4,5,6}', '{}', 'conf-bia-000001')).estado,
  'oficial', 'segunda pessoa torna oficial');
select is((interno.confirmar_resultado(:'r_id', testes.operador('bia'), '{1,2,3,4,5,6}', '{}', 'conf-bia-000001')).estado,
  'oficial', 'reenvio da bia depois da promoção devolve o oficial');
-- a chave de uma pessoa não serve para outra
select throws_ok(format($$ select interno.confirmar_resultado(%L, testes.operador('carla'), '{1,2,3,4,5,6}', '{}', 'conf-bia-000001') $$, :'r_id'),
  'P0001', 'versao_desatualizada', 'a chave da bia não vale para outra pessoa');

select testes.sair();
select is((select count(*) from public.resultado_confirmacao where resultado_id = :'r_id'), 2::bigint,
  'reenvios não gravam confirmação a mais');

select * from finish();
rollback;
