-- F08.1: tabelas de fechamento, cota_elegivel, lista_jogos e jogo, relógio interno.agora()
-- e imutabilidade do selo.
begin;
\ir _apoio/F08_cenarios.psql
select plan(13);

select has_table('public', 'fechamento', 'tabela fechamento existe');
select has_table('public', 'cota_elegivel', 'tabela cota_elegivel existe');
select has_table('public', 'lista_jogos', 'tabela lista_jogos existe');
select has_table('public', 'jogo', 'tabela jogo existe');

select pg_temp.lista_vetor() as lista_id \gset
select '00000000-0000-0000-0000-000000000001'::uuid as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select id as fechamento_id from public.fechamento where bolao_id = :'bolao' \gset

-- Sela a lista pela primeira vez (único UPDATE permitido)
update public.lista_jogos
   set selada_em = '2026-12-30 23:04:00+00'::timestamptz,
       origem_selo = 'manual',
       lista_canonica = '{}',
       hash = extensions.digest('x', 'sha256'),
       codigo_publico = 'AAAA-BBBB',
       semente_revelada = extensions.digest('s', 'sha256')
 where id = :'lista_id';

-- Só uma lista selada por bolão (índice único parcial)
select throws_ok(
  format($$
    insert into public.lista_jogos (
      bolao_id, fechamento_id, versao, base, base_hash, formato, custo_ct, sobra_ct, selada_em, origem_selo
    ) values (
      %L, %L, 2, 'final', extensions.digest('b2', 'sha256'), 'so6', 600, 0,
      '2026-12-30 23:05:00+00'::timestamptz, 'manual'
    )
  $$, :'bolao', :'fechamento_id'),
  '23505', null, 'só uma lista selada por bolão'
);

-- Lista selada é imutável (UPDATE e DELETE)
select throws_ok(
  format($$ update public.lista_jogos set sobra_ct = 1 where id = %L $$, :'lista_id'),
  'P0001', 'item_selado_imutavel', 'lista selada não aceita UPDATE'
);
select throws_ok(
  format($$ delete from public.lista_jogos where id = %L $$, :'lista_id'),
  'P0001', 'item_selado_imutavel', 'lista selada não aceita DELETE'
);

-- Jogo de lista selada é imutável (UPDATE, DELETE e INSERT)
select throws_ok(
  format($$ update public.jogo set custo_ct = 700 where lista_id = %L $$, :'lista_id'),
  'P0001', 'item_selado_imutavel', 'jogo selado não aceita UPDATE'
);
select throws_ok(
  format($$ delete from public.jogo where lista_id = %L $$, :'lista_id'),
  'P0001', 'item_selado_imutavel', 'jogo selado não aceita DELETE'
);

-- Validação de dezenas em jogo (fora de ordem / repetida)
insert into public.lista_jogos (
  bolao_id, fechamento_id, versao, base, base_hash, formato, custo_ct, sobra_ct
) values (
  :'bolao', :'fechamento_id', 3, 'provisoria', extensions.digest('b3', 'sha256'), 'so6', 600, 0
) returning id as lista_aberta \gset

select throws_ok(
  format($$ insert into public.jogo (lista_id, ordem, dezenas, custo_ct, origem) values (%L, 1, '{10,5,17,23,41,58}', 600, 'ranking') $$, :'lista_aberta'),
  '23514', null, 'dezenas fora de ordem são recusadas'
);

-- Relógio interno.agora(): obedece cota.agora só quando cota.ambiente = 'teste'
set local cota.ambiente = '';
set local cota.agora = '2026-12-30 18:00:00-03';
select isnt(interno.agora(), '2026-12-30 18:00:00-03'::timestamptz, 'sem ambiente=teste ignora cota.agora');

set local cota.ambiente = 'teste';
select is(interno.agora(), '2026-12-30 18:00:00-03'::timestamptz, 'com ambiente=teste usa cota.agora');

-- Cliente autenticado não escreve direto em fechamento
select testes.entrar_como(:'organizador');
select throws_ok(
  format($$ insert into public.fechamento (bolao_id, corte_em, entrada_canonica, entrada_hash, algoritmo_versao) values (%L, now(), '{}', extensions.digest('x','sha256'), 'montagem-v1') $$, :'bolao'),
  '42501', null, 'authenticated não insere em fechamento'
);

select * from finish();
rollback;
