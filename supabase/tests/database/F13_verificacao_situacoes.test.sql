-- F13 (revisão): situações da cota na verificação pública que o teste principal não cobria.
-- Antes do fechamento a cota reservada sem pagamento é "reservada_nao_paga" e a paga já aparece
-- como "paga_incluida"; bolão cancelado deixa todo token "inativa" sem dados do bolão; a
-- resposta "inativa" é a mesma para qualquer motivo (não revela se o bolão existe).
begin;
set local cota.ambiente = 'teste';
\ir _apoio/F13_cenarios.psql
select plan(6);

select pg_temp.bolao_fechavel(4, 2, 1, 1200) as bolao \gset
insert into public.verificacao_cota(cota_id, reserva_id, token_hash)
select id, reserva_id, extensions.digest('sit-' || numero, 'sha256')
from public.cota where bolao_id = :'bolao' and reserva_id is not null;

select testes.entrar_servico();
select is(interno.verificacao_por_token(extensions.digest('sit-1', 'sha256')) #>> '{cota,situacao}',
  'paga_incluida', 'paga antes do fechamento');
select is(interno.verificacao_por_token(extensions.digest('sit-3', 'sha256')) #>> '{cota,situacao}',
  'reservada_nao_paga', 'reservada sem pagamento antes do fechamento');
select is(interno.verificacao_por_token(extensions.digest('sit-3', 'sha256')) #>> '{lista}', null,
  'sem lista antes do selo');
select is(interno.verificacao_por_token(extensions.digest('sit-3', 'sha256')) #>> '{semente,revelada_hex}', null,
  'semente so e revelada no selo');
select testes.sair();

update public.bolao set estado = 'cancelado', cancelado_motivo = 'outro' where id = :'bolao';
select testes.entrar_servico();
select is(interno.verificacao_por_token(extensions.digest('sit-1', 'sha256')), '{"cota":{"situacao":"inativa"}}'::jsonb,
  'bolao cancelado deixa a cota inativa sem dados do bolao');
select is(interno.verificacao_por_token(extensions.digest('sit-3', 'sha256')),
  interno.verificacao_por_token(extensions.digest('sit-1', 'sha256')), 'inativa e igual para qualquer cota');
select * from finish();
rollback;
