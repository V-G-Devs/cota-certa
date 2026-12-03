-- F08 (revisão): o selo só revela a semente se ela bate com o compromisso publicado (D-13.12).
-- A Edge confere antes de montar; o banco confere de novo no selo, onde a semente é revelada na
-- mesma transação do hash. Semente trocada depois da montagem não pode ser selada.
begin;
\ir _apoio/F08_cenarios.psql
select plan(3);

set local cota.ambiente = 'teste';

select pg_temp.bolao_fechavel(4, 4, 0, 2500) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset

set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao');
set local cota.agora = '2026-12-30 20:00:00-03';
select interno.finalizar_conciliacao(:'bolao');
select interno.montar_jogos(
  :'bolao', 'final', (select base_final_hash from public.fechamento where bolao_id = :'bolao'),
  pg_temp.lista_json_so6(16, 10000, 600)
) as lista \gset

-- Semente cifrada trocada depois da montagem: não confere com o compromisso.
update public.bolao set semente_cifrada = interno.cifrar(repeat('00', 31) || '02') where id = :'bolao';

set local cota.agora = '2026-12-30 20:04:00-03';
select testes.entrar_como(:'organizador');
select throws_ok(
  format('select selar_lista(%L, %L)', :'bolao', :'lista'),
  'P0001', 'semente_nao_confere',
  'selo manual recusa semente que não bate com o compromisso'
);
select testes.sair();

set local cota.agora = '2026-12-30 22:00:00-03';
select is(interno.selar_vencidos(), 0, 'selo automático também não sela');
select is(
  (select count(*) from public.lista_jogos where bolao_id = :'bolao' and selada_em is not null),
  0::bigint,
  'nenhuma lista selada com semente errada'
);

select * from finish();
rollback;
