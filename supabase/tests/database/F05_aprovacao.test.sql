-- F05.6: aprovação de entrada (telefone só para o organizador, D-14.3) e novo código de convite (L-22).
-- Leituras de tabela como dono (testes.sair).
begin;
\ir _apoio/F05_cenarios.psql
select plan(23);
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org') as b \gset
select testes.sair();
select codigo as cod from convite where bolao_id = :'b' and finalidade = 'participacao' \gset
select pg_temp.participante_apto('bruno') as bruno \gset
select testes.entrar_como(:'bruno');
select public.reservar_cotas(:'cod', 1, 'Bruno Lima', null, true, 1, 'r1');
select throws_ok(format('select public.configurar_aprovacao(%L, true)', :'b'), 'P0001', 'sem_permissao', 'participante não configura');
select testes.entrar_como(:'org');
select is(public.configurar_aprovacao(:'b', true), true, 'aprovação ligada');
select pg_temp.participante_apto('dani') as dani \gset
select testes.entrar_como(:'dani');
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Dani', 'd1'), 'P0001', 'aprovacao_pendente');
select public.entrar_fila(:'cod', 2, 'Dani Souza', true, 1) as pedido \gset
select (:'pedido'::jsonb->>'fila_id') as fd \gset
select is(:'pedido'::jsonb->>'motivo', 'aprovacao', 'pedido de entrada');
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Dani', 'd1b'), 'P0001', 'aprovacao_pendente', 'pedido aberto ainda não reserva');
select testes.entrar_como(:'bruno');
select lives_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Bruno Lima', 'r2'), 'quem já tem cota segue');
select throws_ok(format('select public.listar_pedidos_entrada(%L)', :'b'), 'P0001', 'sem_permissao', 'participante não lista pedidos');
select throws_ok(format('select public.decidir_entrada(%L, true)', :'fd'), 'P0001', 'sem_permissao', 'participante não decide');
select testes.entrar_como(:'org');
select public.listar_pedidos_entrada(:'b') as pedidos \gset
select ok((:'pedidos'::jsonb->0->>'telefone') is not null, 'organizador vê telefone');
select is(:'pedidos'::jsonb->0->>'nome', 'Dani Souza', 'organizador vê o nome');
select is((select count(*)::int from public.notificacao where destinatario_id = :'org' and tipo = 'pedido_aprovacao'), 1, 'aviso do pedido ao organizador (F14.1)');
select testes.sair();
select ok(position(right((select u.phone from auth.users u join perfil p on p.auth_id = u.id where p.id = :'dani'), 8)
  in (select string_agg(titulo || corpo || link, ' ') from public.notificacao where destinatario_id = :'org')) = 0, 'aviso sem telefone');
-- D-14.3: co-organizador não vê telefone
select testes.sair();
select pg_temp.participante_apto('gil') as gil \gset
insert into bolao_papel (bolao_id, perfil_id, papel, ativo) values (:'b', :'gil', 'coorganizador', true);
select testes.entrar_como(:'gil');
select throws_ok(format('select public.listar_pedidos_entrada(%L)', :'b'), 'P0001', 'sem_permissao', 'co-organizador não vê telefone (D-14.3)');
select testes.entrar_como(:'org');
select is(public.decidir_entrada(:'fd', true)->>'estado', 'aprovada', 'aprovado');
select testes.entrar_como(:'dani');
select is((select count(*)::int from public.notificacao where tipo = 'entrada_decidida' and referencia = 'fila:' || :'fd' || ':decidida'), 1, 'aviso da decisão à Dani');
select testes.entrar_como(:'org');
select throws_ok(format('select public.decidir_entrada(%L, false)', :'fd'), 'P0001', 'pedido_ja_decidido');
select testes.entrar_como(:'dani');
select lives_ok(format('select public.reservar_cotas(%L, 2, %L, null, true, 1, %L)', :'cod', 'Dani Souza', 'd2'), 'aprovada reserva');
-- recusa: reservar e entrar na fila respondem pedido_recusado
select pg_temp.participante_apto('fabi') as fabi \gset
select testes.entrar_como(:'fabi');
select (public.entrar_fila(:'cod', 1, 'Fabi', true, 1)->>'fila_id') as ff \gset
select testes.entrar_como(:'org');
select is(public.decidir_entrada(:'ff', false, 'não conheço')->>'estado', 'recusada', 'recusado');
select testes.entrar_como(:'fabi');
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Fabi', 'f1'), 'P0001', 'pedido_recusado');
select throws_ok(format('select public.entrar_fila(%L, 1, %L, true, 1)', :'cod', 'Fabi'), 'P0001', 'pedido_recusado', 'recusada não volta à fila');
-- novo código (L-22)
select testes.entrar_como(:'org');
select public.rotacionar_convite(:'b')->>'codigo' as novo \gset
select isnt(:'novo'::text, :'cod'::text, 'código novo');
select testes.entrar_como(pg_temp.participante_apto('eva'));
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Eva', 'e1'), 'P0001', 'convite_revogado');
select testes.sair();
select is((select count(*)::int from cota where bolao_id = :'b' and estado = 'reservada'), 4, 'reservas mantidas (L-22)');
select * from finish();
rollback;
