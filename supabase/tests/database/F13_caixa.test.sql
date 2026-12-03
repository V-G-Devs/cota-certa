begin;
\ir _apoio/F12_cenarios.psql
select plan(10);

select testes.cenario_bolao('registrado', (
  select jsonb_agg(jsonb_build_object('ordem', n, 'dezenas', '[1,2,4,10,17,29]'::jsonb))
  from generate_series(1, 150) n
), array(select generate_series(1, 149))) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
insert into public.ajuste_cota (bolao_id, tipo, valor_ct, valor_devolvido_ct, estado, chave_fato, motivo)
select :'bolao', 'devolucao_jogo_nao_registrado', 16 + (n <= 24)::int, 0, 'pendente', 'f13:' || n, '+55 69 90000-0099'
from generate_series(1, 36) n;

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
