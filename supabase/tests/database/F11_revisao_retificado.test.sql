-- F11 (revisão), defeito: voltar ao conteúdo de uma versão retificada cria versão nova que pode ser confirmada.
begin;
\ir _apoio/F11_cenarios.psql
select plan(2);
select testes.entrar_servico();
select (interno.propor_resultado(testes.concurso(9103), 'manual', '{1,2,3,4,5,6}', '{}', null, testes.operador('ana'))).id as id \gset v1_
select interno.confirmar_resultado(:'v1_id', testes.operador('bia'), '{1,2,3,4,5,6}', '{}');
select (interno.propor_resultado(testes.concurso(9103), 'manual', '{1,2,3,4,5,7}', '{}', null, testes.operador('ana'))).id as id \gset v2_
select interno.confirmar_resultado(:'v2_id', testes.operador('bia'), '{1,2,3,4,5,7}', '{}');
select (interno.propor_resultado(testes.concurso(9103), 'manual', '{1,2,3,4,5,6}', '{}', null, testes.operador('bia'))).id as id \gset v3_
select isnt(:'v3_id'::uuid, :'v1_id'::uuid, 'reproposta do conteúdo retificado não devolve a versão retificada');
select is((interno.confirmar_resultado(:'v3_id', testes.operador('ana'), '{1,2,3,4,5,6}', '{}')).estado, 'oficial',
  'conteúdo antigo volta a ser oficial com nova dupla confirmação');


select * from finish();
rollback;
