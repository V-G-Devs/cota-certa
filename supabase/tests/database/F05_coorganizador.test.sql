-- F05.8: co-organizador mínimo, um por bolão (D-13.7, D-13.22). Lê o painel; não muda o bolão nem vê telefone.
begin;
\ir _apoio/F05_cenarios.psql
select plan(18);
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org') as b \gset
select public.convidar_coorganizador(:'b') as conv \gset
select (:'conv'::jsonb->>'token') as t \gset
select ok(:'t' ~ '^[23456789A-HJ-NP-Z]{16}$', 'token de 16 caracteres do alfabeto da F04');
select ok((:'conv'::jsonb->>'expira_em')::timestamptz between now() + interval '7 days' - interval '1 minute' and now() + interval '7 days', 'vale 7 dias');
select throws_ok(format('select public.aceitar_coorganizacao(%L)', :'t'), 'P0001', 'organizador_nao_pode');
select pg_temp.participante_apto('gil') as gil \gset
select testes.entrar_como(:'gil');
select throws_ok(format('select public.convidar_coorganizador(%L)', :'b'), 'P0001', 'sem_permissao', 'só o organizador convida');
select is(public.aceitar_coorganizacao(lower(:'t') || ' ')->>'bolao_id', :'b', 'aceito (minúsculas e espaço)');
select is(public.ler_painel(:'b')->>'papel', 'coorganizador', 'lê o painel');
select throws_ok(format('select public.configurar_aprovacao(%L, true)', :'b'), 'P0001', 'sem_permissao');
select throws_ok(format('select public.listar_pedidos_entrada(%L)', :'b'), 'P0001', 'sem_permissao');
select throws_ok(format('select public.rotacionar_convite(%L)', :'b'), 'P0001', 'sem_permissao', 'não troca o código');
select throws_ok(format('select public.reservar_presencial(%L, %L, 1, true, %L)', :'b', 'X Y', 'g1'), 'P0001', 'sem_permissao', 'não cadastra');
select throws_ok(format('select public.remover_coorganizador(%L)', :'b'), 'P0001', 'sem_permissao', 'não se remove pelo organizador');
select testes.entrar_como(:'org');
select testes.sair();
update perfil set nome = 'Gil Torres', nome_curto = 'Gil T.' where id = :'gil';
select testes.entrar_como(:'org');
select is(public.ler_painel(:'b')->'coorganizador'->>'nome_curto', 'Gil T.', 'painel mostra o nome curto do co-organizador');
select throws_ok(format('select public.convidar_coorganizador(%L)', :'b'), 'P0001', 'coorganizador_ja_definido');
-- pendências do painel: pedidos de entrada e fila
select public.configurar_aprovacao(:'b', true);
select testes.sair();
select codigo as cod from convite where bolao_id = :'b' and finalidade = 'participacao' \gset
select testes.entrar_como(pg_temp.participante_apto('dani'));
select public.entrar_fila(:'cod', 1, 'Dani Souza', true, 1);
select testes.entrar_como(:'org');
select is(public.ler_painel(:'b')->'pendencias', jsonb_build_array(jsonb_build_object('tipo', 'pedidos_entrada', 'quantidade', 1,
  'rota', '/bolao/' || :'b' || '/pedidos', 'titulo', 'Pedidos de entrada', 'detalhe', '1 pessoa esperando sua aprovação')),
  'pendência de pedidos (só itens com quantidade)');
select public.remover_coorganizador(:'b');
select testes.sair();
select is((select ativo from bolao_papel where bolao_id = :'b' and perfil_id = :'gil' and papel = 'coorganizador'), false, 'removido');
select testes.entrar_como(:'gil');
select throws_ok(format('select public.ler_painel(%L)', :'b'), 'P0001', 'sem_permissao', 'removido não lê o painel');
select pg_temp.participante_apto('hugo') as hugo \gset
select testes.entrar_como(:'hugo');
select throws_ok(format('select public.aceitar_coorganizacao(%L)', :'t'), 'P0001', 'convite_coorganizacao_invalido');
-- convite vencido
select testes.entrar_como(:'org');
select (public.convidar_coorganizador(:'b')->>'token') as t2 \gset
select testes.sair();
update convite set expira_em = now() - interval '1 second' where codigo = :'t2';
select testes.entrar_como(:'hugo');
select throws_ok(format('select public.aceitar_coorganizacao(%L)', :'t2'), 'P0001', 'convite_coorganizacao_invalido', 'convite vencido');
select * from finish();
rollback;
