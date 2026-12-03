begin;
\ir _apoio/F09_cenarios.psql
select plan(17);

select pg_temp.bolao_montado() as bolao \gset
select pg_temp.bolao_fechavel(2, 2, 0) as fechado \gset
set local cota.agora = '2026-12-30 18:00-03';
select interno.fechar_bolao_servico(:'fechado');
select organizador_id as org_fechado from public.bolao where id = :'fechado' \gset
select perfil_id as organizador from public.bolao_papel where bolao_id = :'bolao' and papel = 'organizador' \gset
select perfil_id as coorganizador from public.bolao_papel where bolao_id = :'bolao' and papel = 'coorganizador' \gset
select perfil_id as participante from public.bolao_papel where bolao_id = :'bolao' and papel = 'participante' limit 1 \gset

select testes.entrar_como(:'organizador');
select public.ler_folha_registro(:'bolao') as folha \gset
select is(:'folha'::jsonb->>'total_jogos', '150', 'folha com 150 jogos');
select is(:'folha'::jsonb->>'esperado_ct', '90000', 'custo esperado em centavos');
select is(:'folha'::jsonb->>'registrados', '0', 'nenhum registro');
select is(:'folha'::jsonb->>'pode_editar', 'true', 'organizador edita');
select is(:'folha'::jsonb#>>'{jogos,4,volante}', '2', 'jogo 5 no volante 2');
select is(:'folha'::jsonb#>>'{jogos,4,status}', 'pendente', 'jogo sem versão fica pendente');
select is((:'folha'::jsonb->>'limite_registro')::timestamptz, '2026-12-31T17:00:00-03:00'::timestamptz, 'prazo configurado');
select is((:'folha'::jsonb->>'sorteio_previsto_em')::timestamptz, '2026-12-31T20:00:00-03:00'::timestamptz, 'sorteio do concurso');
select ok(:'folha' !~ '\+55|telefone|comprovante', 'folha sem contatos nem comprovantes');
select is(:'folha'::jsonb->'cotas_elegiveis', to_jsonb(array(select generate_series(1, 36))),
  'organizador recebe os números congelados para a prévia de devolução');

select testes.entrar_como(:'coorganizador');
select is(public.ler_folha_registro(:'bolao'), (:'folha'::jsonb - 'cotas_elegiveis') || '{"pode_editar":false}', 'co-organizador só lê');
select ok(not (public.ler_folha_registro(:'bolao') ? 'cotas_elegiveis'), 'prévia somente para organizador');
select testes.entrar_como(:'participante');
select throws_ok(format('select public.ler_folha_registro(%L)', :'bolao'), 'P0001', 'sem_permissao', 'participante não lê a folha');
select testes.entrar_como(:'org_fechado');
select throws_ok(format('select public.ler_folha_registro(%L)', :'fechado'), 'P0001', 'lista_nao_selada', 'bolão fechado ainda sem selo');
select testes.sair();

update public.concurso set encerra_apostas_em = '2026-12-31 16:30-03' where modalidade = 'megasena' and numero = 0;
select testes.entrar_como(:'organizador');
select is((public.ler_folha_registro(:'bolao')->>'limite_registro')::timestamptz,
  '2026-12-31 16:30-03'::timestamptz, 'encerramento do concurso antecipa o limite');
select testes.sair();
select ok(coalesce((limites_canal #>> '{loterica,jogos_por_volante}')::int > 0, false), 'seed configura os volantes')
  from public.config_loteria where modalidade = 'megasena' and versao = 1;

update public.perfil set nome = null, nome_curto = null where id = :'organizador';
select testes.entrar_como(:'organizador');
select is(public.ler_folha_registro(:'bolao')->>'organizador_nome', 'Organizador',
  'folha segue legível quando o perfil da organização não tem nome');
select testes.sair();

select * from finish();
rollback;
