-- F11 (revisão), defeito: divergência API x manual compara as dezenas, não o hash (as faixas mudam quando a
begin;
\ir _apoio/F11_cenarios.psql
select plan(2);
select testes.entrar_servico();
-- Caixa publica o rateio depois das dezenas).
select (interno.propor_resultado(testes.concurso(9101), 'api_caixa', '{1,2,3,4,5,6}', '{}')).id as id \gset a1_
select (interno.propor_resultado(testes.concurso(9101), 'api_caixa', '{1,2,3,4,5,6}',
  '{"sena":{"ganhadores":2,"valor_ct":100000,"base":"bruto"}}')).id as id \gset a2_
select interno.confirmar_resultado(:'a2_id', testes.operador('ana'), '{1,2,3,4,5,6}',
  '{"sena":{"ganhadores":2,"valor_ct":100000,"base":"bruto"}}');
select is((interno.confirmar_resultado(:'a2_id', testes.operador('bia'), '{1,2,3,4,5,6}',
  '{"sena":{"ganhadores":2,"valor_ct":100000,"base":"bruto"}}')).estado, 'oficial',
  'API com rateio publicado depois vira oficial (mesmas dezenas da versão sem rateio)');

select interno.propor_resultado(testes.concurso(9102), 'api_caixa', '{1,2,3,4,5,6}', '{}');
select (interno.propor_resultado(testes.concurso(9102), 'manual', '{1,2,3,4,5,6}',
  '{"quina":{"ganhadores":40,"valor_ct":5000000,"base":"bruto"}}', null, testes.operador('ana'))).id as id \gset m2_
select is((interno.confirmar_resultado(:'m2_id', testes.operador('bia'), '{1,2,3,4,5,6}',
  '{"quina":{"ganhadores":40,"valor_ct":5000000,"base":"bruto"}}')).estado, 'oficial',
  'manual com as mesmas dezenas da API e faixas preenchidas vira oficial');


select * from finish();
rollback;
