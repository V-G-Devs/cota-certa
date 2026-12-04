-- F13 (revisão): a forma pública da verificação traz o resultado aplicado e, por jogo, se vale
-- para o prêmio e as dezenas reais da correção, para o navegador refazer a conferência com o port
-- Dart (paridade em app/test/integracao/conferencia_vetores_test.dart) e comparar com os totais
-- que o rateio usou. Sem resultado aplicado, a chave vem nula.
begin;
set local cota.ambiente = 'teste';
\ir _apoio/F13_cenarios.psql
select plan(9);

select testes.cenario_bolao('montado', testes.jogos_virada(), '{}') as sem_resultado \gset
select encode(hash, 'hex') as hash_sem from public.lista_jogos where bolao_id = :'sem_resultado' \gset

select testes.bolao_rateavel(3) as premiado \gset
select encode(hash, 'hex') as hash_premiado, codigo_publico as codigo_premiado
  from public.lista_jogos where bolao_id = :'premiado' \gset
select r.id as resultado, r.dezenas::text as sorteadas
  from public.resultado r join public.resultado_aplicacao ra on ra.resultado_id = r.id
  where ra.bolao_id = :'premiado' \gset

-- Conferência verdadeira: contagens refeitas sobre as dezenas seladas, jogo 02 corrigido no registro.
insert into public.registro_jogo (jogo_id, versao, status, dezenas_reais, custo_real_ct, declarado_em, ator_id, motivo)
select j.id, 2, 'corrigido', '{4,10,17,29,44,60}', j.custo_ct, now(), b.organizador_id, 'dezena trocada na lotérica'
from public.jogo j join public.lista_jogos l on l.id = j.lista_id join public.bolao b on b.id = l.bolao_id
where l.bolao_id = :'premiado' and j.ordem = 2;
update public.conferencia_jogo cj set
  registro_versao = case when j.ordem = 2 then 2 else cj.registro_versao end,
  vale_para_premio = j.ordem in (1, 2),
  contagens = interno.contagens_jogo(
    case when j.ordem = 2 then '{4,10,17,29,44,60}'::smallint[] else j.dezenas end,
    :'sorteadas'::smallint[]) - 'acertos'
from public.jogo j where j.id = cj.jogo_id and cj.bolao_id = :'premiado';

select interno.contagens_premio(:'premiado', :'resultado') as totais_rateio \gset
select testes.entrar_servico();
select interno.verificacao_por_selo(:'codigo_premiado', :'hash_premiado') as publico \gset

select is(:'publico'::jsonb #>> '{conferencia,estado_resultado}', 'oficial', 'estado do resultado aplicado');
select is(:'publico'::jsonb #> '{conferencia,sorteadas}', to_jsonb(:'sorteadas'::smallint[]), 'dezenas sorteadas');
select is(jsonb_array_length(:'publico'::jsonb #> '{conferencia,jogos}'),
  (select count(*)::int from public.jogo j join public.lista_jogos l on l.id = j.lista_id
   where l.bolao_id = :'premiado'), 'um item por jogo selado');
select is(:'publico'::jsonb #> '{conferencia,jogos,1,dezenas_reais}', '[4,10,17,29,44,60]'::jsonb,
  'correção traz as dezenas reais');
select ok(not (:'publico'::jsonb #> '{conferencia,jogos,0}') ? 'dezenas_reais', 'jogo sem correção usa a lista selada');
select is(:'publico'::jsonb #> '{conferencia,totais}', :'totais_rateio'::jsonb,
  'totais iguais aos do rateio');

-- O que o navegador faz: refaz cada jogo (dezenas seladas ou as reais da correção) e compara com
-- os totais. O cenário usa canônica fictícia; as dezenas seladas vêm de public.jogo, que a
-- canônica real reproduz (vetor C028-3EBE em F13_verificacao_publica).
select is((
  with refeito as (
    select interno.contagens_jogo(
      coalesce(
        (select array_agg(d::smallint) from jsonb_array_elements_text(item->'dezenas_reais') d),
        j.dezenas),
      :'sorteadas'::smallint[]) as cont
    from jsonb_array_elements(:'publico'::jsonb #> '{conferencia,jogos}') item
    join public.jogo j on j.ordem = (item->>'ordem')::int
    join public.lista_jogos l on l.id = j.lista_id and l.bolao_id = :'premiado'
    where (item->>'vale_para_premio')::boolean
  )
  select jsonb_build_object('sena', sum((cont->>'sena')::bigint), 'quina', sum((cont->>'quina')::bigint),
    'quadra', sum((cont->>'quadra')::bigint)) from refeito
), :'publico'::jsonb #> '{conferencia,totais}', 'conferência refeita a partir do payload confere');

select ok((:'publico'::jsonb -> 'conferencia')::text !~ 'jogo_id|registro_versao|declarado_por|motivo|lotérica',
  'conferência sem ids nem dados do registro');
select is(interno.verificacao_por_selo((select codigo_publico from public.lista_jogos where bolao_id = :'sem_resultado'),
  :'hash_sem') -> 'conferencia', 'null'::jsonb, 'sem resultado aplicado não há conferência');

select * from finish();
rollback;
