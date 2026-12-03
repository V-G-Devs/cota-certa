-- F08 (revisão): o ranking que vai para a montagem é o congelado no fechamento (entrada_hash, D-13.12).
-- Confirmar um pagamento durante as 2 h muda o ranking "ao vivo" (só conta participante pago), mas a
-- candidata, inclusive a final, tem de usar o ranking vinculado no fechar_bolao, senão o entrada_hash
-- publicado não reproduz a lista selada.
begin;
\ir _apoio/F08_cenarios.psql
select plan(4);

set local cota.ambiente = 'teste';

-- 3 cotas: 2 pagas (um participante), 1 com pagamento informado.
select pg_temp.bolao_fechavel(3, 2, 1, 2500) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select id as pago from public.participante where bolao_id = :'bolao' and nome_curto = 'Pago 1' \gset
select id as informado from public.participante where bolao_id = :'bolao' and nome_curto = 'Informado 1' \gset
select p.id as pag_informado
  from public.pagamento p join public.reserva r on r.id = p.reserva_id
 where r.participante_id = :'informado' \gset

insert into public.sugestao (bolao_id, participante_id, dezenas, surpresinha) values
  (:'bolao', :'pago', '{1,2,3,4,5,6}', false),
  (:'bolao', :'informado', '{7,8,9,10,11,12}', false);

set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao');

-- Ranking congelado no fechamento, no formato da entrada da montagem.
select coalesce(jsonb_agg(jsonb_build_object('dezena', (par ->> 0)::int, 'votos', (par ->> 1)::int)
                          order by (par ->> 1)::int desc, (par ->> 0)::int), '[]'::jsonb) as congelado
  from public.fechamento f,
       jsonb_array_elements(f.entrada_canonica::jsonb -> 'ranking') par
 where f.bolao_id = :'bolao' \gset

select is(
  interno.ler_entrada_montagem(:'bolao') -> 'ranking',
  :'congelado'::jsonb,
  'antes da confirmação a entrada usa o ranking do fechamento'
);

-- Organizador confirma o Pix do informado durante as 2 h: o ranking ao vivo passa a ter 12 dezenas.
set local cota.agora = '2026-12-30 19:00:00-03';
select testes.entrar_como(:'organizador');
select conciliar_pagamentos_manuais(
  :'bolao',
  jsonb_build_array(jsonb_build_object('pagamento_id', :'pag_informado', 'decisao', 'confirmar')),
  'k-ranking-1'
);
select testes.sair();

select is(jsonb_array_length(interno.ranking_sugestoes(:'bolao')), 12, 'ranking ao vivo mudou com a confirmação');

select is(
  interno.ler_entrada_montagem(:'bolao') -> 'ranking',
  :'congelado'::jsonb,
  'candidata provisória continua com o ranking vinculado no fechamento'
);

-- Depois do corte, a candidata final também usa o ranking congelado.
set local cota.agora = '2026-12-30 20:00:00-03';
select interno.finalizar_conciliacao(:'bolao');
select is(
  interno.ler_entrada_montagem(:'bolao') -> 'ranking',
  :'congelado'::jsonb,
  'candidata final remontada com o ranking do entrada_hash (D-13.12)'
);

select * from finish();
rollback;
