-- PGX-399: correções da segunda revisão do PR #10 (F05). Um bloco por achado.
-- Leituras de tabela e de funções internas como dono (testes.sair).
begin;
\ir _apoio/F05_cenarios.psql
select plan(18);
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');

-- 1 e 4. Aceitar a oferta da fila exige os combinados vigentes (D-14.4) e guarda o "dividida com".
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org', 40, 4) as b1 \gset
select testes.sair();
select codigo as cod1 from convite where bolao_id = :'b1' and finalidade = 'participacao' \gset
select pg_temp.lotar(:'b1');
select pg_temp.participante_apto('ana') as ana \gset
select testes.entrar_como(:'ana');
select (public.entrar_fila(:'cod1', 2, 'Ana Paula', true, 1)->>'fila_id') as fa \gset
select testes.entrar_como(:'org');
select public.versionar_combinados(:'b1', '{"modo_numeros":"surpresinha"}');
select testes.sair();
select pg_temp.liberar(:'b1', 2);
select testes.entrar_servico();
select interno.ofertar_vaga(:'b1');
select testes.entrar_como(:'ana');
select throws_ok(format('select public.aceitar_oferta_vaga(%L, 2, null, null, %L)', :'fa', 'rv-o0'), 'P0001',
  'combinados_nao_aceitos', 'oferta sem versão dos combinados é recusada');
select throws_ok(format('select public.aceitar_oferta_vaga(%L, 2, 1, null, %L)', :'fa', 'rv-o1'), 'P0001',
  'combinados_desatualizados', 'oferta com os combinados v1 depois da v2 é recusada');
select lives_ok(format('select public.aceitar_oferta_vaga(%L, 2, 2, %L, %L)', :'fa', 'Bia Lopes', 'rv-o2'),
  'oferta aceita com os combinados v2');
select testes.sair();
select is((select count(*)::int from aceite_combinado a join combinado_versao cv on cv.id = a.versao_id
            join participante p on p.id = a.participante_id
           where p.perfil_id = :'ana' and cv.versao = 2), 1, 'aceite da v2 gravado ao aceitar a oferta');
select is((select count(*)::int from cota c join participante p on p.id = c.titular_id
           where p.perfil_id = :'ana' and c.nota_compartilhamento = 'Bia Lopes'), 2, '"dividida com" chega às cotas da oferta');

-- 2. Desligar a aprovação libera os pedidos abertos: viram aprovados, com aviso, e saem do painel.
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org', 40, 4) as b2 \gset
select public.configurar_aprovacao(:'b2', true);
select testes.sair();
select codigo as cod2 from convite where bolao_id = :'b2' and finalidade = 'participacao' \gset
select pg_temp.participante_apto('carla') as carla \gset
select testes.entrar_como(:'carla');
select (public.entrar_fila(:'cod2', 1, 'Carla Dias', true, 1)->>'fila_id') as fc \gset
select testes.entrar_como(:'org');
select public.configurar_aprovacao(:'b2', false);
select testes.sair();
select is((select estado from fila_entrada where id = :'fc'), 'aprovada', 'pedido aberto vira aprovado ao desligar a aprovação');
select is((select status from participante where perfil_id = :'carla' and bolao_id = :'b2'), 'ativo', 'participante deixa de estar pendente');
select is((select count(*)::int from public.notificacao where destinatario_id = :'carla' and tipo = 'entrada_decidida'
            and referencia = 'fila:' || :'fc' || ':decidida'), 1, 'aviso de entrada aprovada');
select testes.entrar_como(:'org');
select ok(not (public.ler_painel(:'b2')->'pendencias' @> '[{"tipo":"pedidos_entrada"}]'), 'painel sem pedido de entrada');
select throws_ok(format('select public.decidir_entrada(%L, false)', :'fc'), 'P0001', 'pedido_ja_decidido',
  'recusar depois de desligar não acontece');
select testes.entrar_como(:'carla');
select lives_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod2', 'Carla Dias', 'rv-c1'),
  'liberada reserva direto');
select testes.sair();
select is((select estado from fila_entrada where id = :'fc'), 'atendida', 'a aprovação é consumida pela reserva');

-- 3. A situação de quem abre o convite diz se a entrada está liberada (o app não deduz).
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org', 40, 4) as b3 \gset
select public.configurar_aprovacao(:'b3', true);
select testes.sair();
select codigo as cod3 from convite where bolao_id = :'b3' and finalidade = 'participacao' \gset
select pg_temp.participante_apto('dani') as dani \gset
select pg_temp.participante_apto('eli') as eli \gset
select testes.entrar_como(:'dani');
select (public.entrar_fila(:'cod3', 1, 'Dani Souza', true, 1)->>'fila_id') as fd \gset
select testes.entrar_como(:'eli');
select public.entrar_fila(:'cod3', 1, 'Eli Ramos', true, 1);
select testes.entrar_como(:'org');
select public.decidir_entrada(:'fd', true);
select testes.sair();
select pg_temp.lotar(:'b3');
select testes.entrar_como(:'dani');
select public.entrar_fila(:'cod3', 1, 'Dani Souza', true, 1);
select testes.sair();
select is(interno.minha_situacao_convite(:'b3', :'dani')->'fila'->>'motivo', 'lotacao',
  'aprovada que entrou na fila por lotação: a fila mostrada é a de lotação');
select is((interno.minha_situacao_convite(:'b3', :'dani')->>'entrada_liberada')::boolean, true,
  'mesmo assim a entrada está liberada');
select is((interno.minha_situacao_convite(:'b3', :'eli')->>'entrada_liberada')::boolean, false,
  'pedido ainda aberto: entrada não liberada');

-- 5. Co-organizador não recebe a pendência de pedidos, que só o organizador pode abrir.
select pg_temp.participante_apto('gil') as gil \gset
insert into bolao_papel (bolao_id, perfil_id, papel, ativo) values (:'b3', :'gil', 'coorganizador', true);
select testes.entrar_como(:'gil');
select ok(not (public.ler_painel(:'b3')->'pendencias' @> '[{"tipo":"pedidos_entrada"}]'),
  'co-organizador não vê pedidos de entrada no painel');
select ok(public.ler_painel(:'b3')->'pendencias' @> '[{"tipo":"fila"}]', 'co-organizador continua vendo a fila');
select testes.entrar_como(:'org');
select ok(public.ler_painel(:'b3')->'pendencias' @> '[{"tipo":"pedidos_entrada","quantidade":1}]',
  'organizador continua vendo o pedido');
select * from finish();
rollback;
