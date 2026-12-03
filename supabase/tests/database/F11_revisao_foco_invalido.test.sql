-- F11 (revisão), foco de revisão: dezenas fora de 1..60 ou com menos/mais de 6 são recusadas e nada é gravado.
begin;
\ir _apoio/F11_cenarios.psql
select plan(4);
select testes.entrar_servico();
select throws_ok($$ select interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,10,17,29,44,61}', '{}') $$,
  'P0001', 'resultado_invalido', 'foco: dezena 61 recusada');
select throws_ok($$ select interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,10,17,29,44}', '{}') $$,
  'P0001', 'resultado_invalido', 'foco: cinco dezenas recusadas');
select throws_ok($$ select interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,10,17,29,44,55,60}', '{}') $$,
  'P0001', 'resultado_invalido', 'foco: sete dezenas recusadas');
select testes.sair();
select is((select count(*) from public.resultado where concurso_id = testes.concurso(0)), 0::bigint,
  'foco: resultado inválido nunca é gravado');


select * from finish();
rollback;
