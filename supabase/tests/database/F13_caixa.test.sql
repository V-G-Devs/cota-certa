begin;
\ir _apoio/F12_cenarios.psql
select plan(12);

select testes.cenario_bolao('registrado', (
  select jsonb_agg(jsonb_build_object('ordem', n, 'dezenas', '[1,2,4,10,17,29]'::jsonb))
  from generate_series(1, 150) n
), array(select generate_series(1, 149))) as bolao \gset
update public.bolao set total_cotas = 36 where id = :'bolao';
with novas as (
  insert into public.cota (bolao_id, numero, estado, valor_ct, titular_id)
  select c.bolao_id, n, 'paga', c.valor_ct, c.titular_id
  from public.cota c cross join generate_series(3, 36) n
  where c.bolao_id = :'bolao' and c.numero = 1
  returning id, bolao_id, numero, valor_ct, titular_id
)
insert into public.cota_elegivel (fechamento_id, cota_id, titular_id, numero, peso, valor_ct)
select f.id, n.id, n.titular_id, n.numero, 1, n.valor_ct
from novas n join public.fechamento f on f.bolao_id = n.bolao_id;
insert into public.ajuste_cota (bolao_id, cota_id, tipo, valor_ct, valor_devolvido_ct, estado, chave_fato, motivo)
select bolao_id, id, 'devolucao_jogo_nao_registrado', 16 + (numero <= 24)::int,
  0, 'pendente', 'f13:' || numero, '+55 69 90000-0099'
from public.cota where bolao_id = :'bolao';

select is((select count(*) from public.cota_elegivel ce join public.fechamento f on f.id = ce.fechamento_id
  where f.bolao_id = :'bolao'), 36::bigint, '36 cotas elegiveis');
select is((select sum(ce.valor_ct)::bigint from public.cota_elegivel ce join public.fechamento f on f.id = ce.fechamento_id
  where f.bolao_id = :'bolao'), 90000::bigint, '36 cotas de 2.500 ct');
select is(interno.caixa_bolao(:'bolao')->>'entradas_ct', '90000', 'entradas');
select is(interno.caixa_bolao(:'bolao')->>'custo_planejado_ct', '90000', 'custo selado');
select is(interno.caixa_bolao(:'bolao')->>'custo_registrado_ct', '89400', 'custo registrado');
select is(interno.caixa_bolao(:'bolao')->>'sobra_ct', '0', 'sem sobra');
select is(interno.caixa_bolao(:'bolao') #>> '{devolucoes,devido_ct}', '600', 'devolucao devida');
select is(interno.caixa_bolao(:'bolao') #>> '{devolucoes,itens}', '36', 'contagem de devolucoes');
select is((select sum((l->>'valor_ct')::bigint)::bigint
  from jsonb_array_elements(interno.caixa_bolao(:'bolao')->'linhas') l where l->>'tipo' = 'entrada'),
  90000::bigint, 'entradas conferem com as linhas');
select ok(not has_function_privilege('authenticated', 'interno.caixa_bolao(uuid)', 'EXECUTE'), 'caixa interno');
select testes.entrar_como(testes.perfil('bia'));
select ok(public.ler_transparencia(:'bolao')->'caixa' is not null, 'membro le a secao caixa');
select ok((public.ler_transparencia(:'bolao')->'caixa')::text !~ 'nome_curto|\+55|comprovante|chave_pix',
  'caixa sem dados individuais');

select * from finish();
rollback;
