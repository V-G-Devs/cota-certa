-- PGX-405 + PGX-404: uma criação de cobrança em andamento (POST ao provedor sem resposta registrada)
-- segura os segredos da conexão; a desconexão conta essa criação e a limpeza espera.
begin;
\ir _apoio/F16_cenarios.psql
select plan(4);

select testes.f16_automatico(:'b') as conexao \gset
select testes.reservar(:'b', :'bruno', 2) as reserva \gset
select (interno.preparar_pagamento(:'reserva', :'bruno', 'f16-criacao-desc') ->> 'pagamento_id') as pag \gset
select is(interno.reservar_criacao_cobranca(:'pag', :'conexao'), 'reservada');

select is(interno.desconectar_conexao_abacatepay(:'conexao', 'teste'), 1, 'a desconexão conta a criação em andamento');
select is((select count(*) from interno.conexoes_para_limpar() where id = :'conexao')::int, 0,
  'a limpeza espera a criação em andamento');
select is(interno.apagar_segredos_conexao(:'conexao', 'webh_1'), false, 'os segredos não são apagados');

select * from finish();
rollback;
