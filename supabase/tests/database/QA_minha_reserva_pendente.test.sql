-- PGX-462: a Carteira precisa achar a reserva ainda não paga de quem está logado para voltar ao Pix.
begin;
\ir _apoio/F06_cenarios.psql
select plan(6);

select testes.bolao_aberto(10, 2500, 'CART26') as bolao \gset
select testes.criar_usuario('+5511987650081', 'Ana Silva') as perfil_a \gset
select testes.criar_usuario('+5511987650082', 'Bruno Souza') as perfil_b \gset
select testes.reservar(:'bolao', :'perfil_a', 2) as reserva \gset

select has_function('public', 'minha_reserva_pendente', array['uuid']);

select testes.entrar_como(:'perfil_a');
select is((public.minha_reserva_pendente(:'bolao')) ->> 'reserva_id', :'reserva', 'titular acha a reserva ativa');
select ok((public.minha_reserva_pendente(:'bolao')) ? 'expira_em', 'devolve quando a reserva vence');
select testes.sair();

select testes.entrar_como(:'perfil_b');
select is(public.minha_reserva_pendente(:'bolao'), null, 'outra pessoa não vê a reserva alheia');
select testes.sair();

-- reserva com pagamento confirmado não aparece como pendente
insert into public.pagamento (bolao_id, reserva_id, meio, estado, valor_esperado_ct, txid, confirmado_em)
values (:'bolao', :'reserva', 'dinheiro', 'confirmado', 5000, 'CART26C01', now());
select testes.entrar_como(:'perfil_a');
select is(public.minha_reserva_pendente(:'bolao'), null, 'reserva paga não é pendente');
select testes.sair();

select throws_ok(format('select public.minha_reserva_pendente(%L)', :'bolao'), 'P0001', null, 'sem login falha');

select * from finish();
rollback;
