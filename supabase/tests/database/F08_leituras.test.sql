-- F08.10: ler_fechamento por papel (sem nomes de inadimplentes para participante) e ler_lista_selada.
begin;
\ir _apoio/F08_cenarios.psql
select plan(13);

-- 38 cotas: 36 pagas (90.000 ct), 2 informadas
select pg_temp.bolao_fechavel(38, 36, 2, 2500) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select perfil_id as coorganizador from public.bolao_papel where bolao_id = :'bolao' and papel = 'coorganizador' and ativo limit 1 \gset
select perfil_id as participante from public.bolao_papel where bolao_id = :'bolao' and papel = 'participante' and ativo limit 1 \gset
select testes.criar_usuario(pg_temp.proximo_telefone(), 'Fora F08') as fora \gset

set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao');

-- 1..2) Organizador durante as 2 h vê fase = 'conciliando' e 2 pendentes_confirmacao
select testes.entrar_como(:'organizador');
select is(public.ler_fechamento(:'bolao') ->> 'fase', 'conciliando', 'durante as 2 h fase = conciliando');
select is((public.ler_fechamento(:'bolao') ->> 'pendentes_confirmacao')::int, 2, 'organizador vê 2 pendentes_confirmacao');

-- 3..4) Participante e co-organizador não recebem verificacoes_pendentes nem pendentes_confirmacao
select testes.entrar_como(:'participante');
select ok(
  not (public.ler_fechamento(:'bolao') ? 'verificacoes_pendentes')
  and not (public.ler_fechamento(:'bolao') ? 'pendentes_confirmacao')
  and not (public.ler_fechamento(:'bolao') ? 'devolucoes_pendentes'),
  'participante não recebe chaves privadas de conciliação/verificação'
);
select testes.entrar_como(:'coorganizador');
select ok(
  not (public.ler_fechamento(:'bolao') ? 'verificacoes_pendentes')
  and not (public.ler_fechamento(:'bolao') ? 'pendentes_confirmacao'),
  'co-organizador não recebe chaves de conciliação'
);

-- 5) Não membro recebe sem_permissao
select testes.entrar_como(:'fora');
select throws_ok(
  format($$ select public.ler_fechamento(%L) $$, :'bolao'),
  'P0001', 'sem_permissao',
  'não membro recebe sem_permissao em ler_fechamento'
);

-- Finaliza às 20:00 e grava 150 jogos finais
select testes.sair();
set local cota.agora = '2026-12-30 20:00:00-03';
select interno.finalizar_conciliacao(:'bolao');
select pg_temp.lista_json_so6(150, 90000, 600) as lista150 \gset
select interno.montar_jogos(
  :'bolao', 'final', (select base_final_hash from public.fechamento where bolao_id = :'bolao'), :'lista150'::jsonb
) as lista_final \gset

-- 6..9) Depois da finalização: fase = revisao, lista.jogos = 150, previa com 3 itens, verificacoes_pendentes = 2
select testes.entrar_como(:'organizador');
select is(public.ler_fechamento(:'bolao') ->> 'fase', 'revisao', 'após finalização fase = revisao');
select is((public.ler_fechamento(:'bolao') #>> '{lista,jogos}')::int, 150, 'lista.jogos = 150');
select is(jsonb_array_length(public.ler_fechamento(:'bolao') #> '{lista,previa}'), 3, 'previa com 3 itens');
select is(jsonb_array_length(public.ler_fechamento(:'bolao') -> 'verificacoes_pendentes'), 2, 'organizador vê 2 verificacoes_pendentes');

-- 10) Antes do selo, ler_lista_selada -> lista_nao_selada
select throws_ok(
  format($$ select public.ler_lista_selada(%L) $$, :'bolao'),
  'P0001', 'lista_nao_selada',
  'antes do selo ler_lista_selada lança lista_nao_selada'
);

-- 11..12) Depois do selo, participante lê codigo_publico XXXX-XXXX e 150 jogos
set local cota.agora = '2026-12-30 20:04:00-03';
select public.selar_lista(:'bolao', :'lista_final');

select testes.entrar_como(:'participante');
select matches(
  public.ler_lista_selada(:'bolao') ->> 'codigo_publico',
  '^[0-9A-F]{4}-[0-9A-F]{4}$',
  'codigo_publico no formato XXXX-XXXX'
);
select is(
  jsonb_array_length(public.ler_lista_selada(:'bolao') -> 'jogos'),
  150,
  'participante lê todos os 150 jogos da lista selada'
);

-- 13) Orçamento 500 -> fase = sem_jogos
select testes.sair();
select pg_temp.bolao_fechavel(1, 1, 0, 500) as bolao_zero \gset
select organizador_id as org_zero from public.bolao where id = :'bolao_zero' \gset
set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao_zero');
set local cota.agora = '2026-12-30 20:00:00-03';
select interno.finalizar_conciliacao(:'bolao_zero');

select testes.entrar_como(:'org_zero');
select is(public.ler_fechamento(:'bolao_zero') ->> 'fase', 'sem_jogos', 'orçamento 500 dá fase = sem_jogos');

select * from finish();
rollback;
