-- F09 integração: ciclo do registro com papéis reais (anon, authenticated de fora, participante,
-- co-organizador, organizador e serviço). Folha -> marcações pela RPC (com repetição da mesma chave)
-- -> correção -> conclusão com um jogo declarado -> devoluções lidas por papel -> cadeia de auditoria.
begin;
\ir _apoio/F09_cenarios.psql
select plan(19);

select pg_temp.bolao_montado(12, 3) as bolao \gset
select pg_temp.bolao_montado(4, 1) as outro \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select organizador_id as estranho from public.bolao where id = :'outro' \gset
select perfil_id as coorganizador from public.bolao_papel where bolao_id = :'bolao' and papel = 'coorganizador' \gset
select perfil_id as participante from public.bolao_papel where bolao_id = :'bolao' and papel = 'participante' limit 1 \gset
select pg_temp.jogo_da_ordem(:'bolao', 1) as jogo1, pg_temp.jogo_da_ordem(:'bolao', 12) as jogo12 \gset
select array_agg(pg_temp.jogo_da_ordem(:'bolao', x) order by x) as jogos_1_11 from generate_series(1, 11) x \gset

set local cota.agora = '2026-12-31 09:00-03';

-- anon: nenhuma RPC da F09 nem a tabela
select testes.entrar_anonimo();
select throws_ok(format('select public.ler_folha_registro(%L)', :'bolao'), '42501', null, 'anon não lê a folha');
select throws_ok(format('select public.marcar_registro_jogo(%L, 1, %L)', :'jogo1', 'int-f09-anon'), '42501', null, 'anon não marca');
select throws_ok(format('select public.concluir_registro(%L, 0, %L, null, %L)', :'bolao', '{}', 'int-f09-anon'), '42501', null, 'anon não conclui');
select throws_ok('select count(*) from public.registro_jogo', '42501', null, 'anon não lê registro_jogo');

-- authenticated de outro bolão e participante: sem_permissao
select testes.entrar_como(:'estranho');
select throws_ok(format('select public.ler_folha_registro(%L)', :'bolao'), 'P0001', 'sem_permissao', 'organizador de outro bolão não lê');
select throws_ok(format('select public.marcar_registro_jogo(%L, 1, %L)', :'jogo1', 'int-f09-est1'), 'P0001', 'sem_permissao', 'organizador de outro bolão não marca');
select testes.entrar_como(:'participante');
select throws_ok(format('select public.marcar_registro_jogo(%L, 1, %L)', :'jogo1', 'int-f09-par1'), 'P0001', 'sem_permissao', 'participante não marca');
select throws_ok(format('select public.corrigir_registro_jogo(%L, %L, %L, null, %L)', :'jogo1', '{1,2,3,4,5,6}', 'x', 'int-f09-par2'),
  'P0001', 'sem_permissao', 'participante não corrige');
select throws_ok('select count(*) from public.registro_jogo', '42501', null, 'authenticated não lê registro_jogo direto');

-- organizador marca os jogos 1..11 pela RPC; a fila reenvia a marcação do jogo 1 com a mesma chave
select testes.entrar_como(:'organizador');
select is((select count(*) from unnest(:'jogos_1_11'::uuid[]) with ordinality as j(id, n)
            where (public.marcar_registro_jogo(j.id, ((j.n::int - 1) / 3) + 1, 'int-f09-m' || lpad(j.n::text, 4, '0')))->>'status' = 'registrado'),
  11::bigint, 'onze marcações pela RPC');
select is(public.marcar_registro_jogo(:'jogo1', 1, 'int-f09-m0001')->>'versao', '1', 'reenvio da fila não cria versão nova');
select is(public.corrigir_registro_jogo(:'jogo1', '{4,10,17,22,44,55,60}', 'Bilhete com 7 dezenas', null, 'int-f09-c0001')->>'status',
  'corrigido', 'correção antes de concluir sem prova');
select is(public.ler_folha_registro(:'bolao')->>'registrados', '11', 'folha conta registrados e corrigidos');

-- co-organizador lê a mesma folha, sem editar
select testes.entrar_como(:'coorganizador');
select is(public.ler_folha_registro(:'bolao')->>'pode_editar', 'false', 'co-organizador lê sem editar');

-- conclusão: jogo 12 declarado; esperado inclui o custo real do jogo corrigido (7 dezenas = 7 × 600)
set local cota.agora = '2026-12-31 16:00-03';
select testes.entrar_como(:'organizador');
select is(public.concluir_registro(:'bolao', 10200, array[:'jogo12']::uuid[], 'Sistema da lotérica caiu', 'int-f09-r0001')
            - 'estado' - 'registrados' - 'nao_registrados',
  '{"esperado_ct":10200,"valor_pago_ct":10200,"diferenca_ct":0,"devolucao_total_ct":600}'::jsonb,
  'esperado usa o custo real do corrigido e a devolução é o custo do declarado');

-- devoluções: organizador vê todas; participante só as próprias
select is((select sum((d->>'valor_devido_ct')::bigint) from jsonb_array_elements(public.ler_devolucoes(:'bolao')) d
            where d->>'tipo' = 'devolucao_jogo_nao_registrado'), 600::numeric, 'organizador vê as parcelas somando 600');
select testes.entrar_como(:'participante');
select ok(jsonb_array_length(public.ler_devolucoes(:'bolao')) between 1 and 3, 'participante vê só as próprias parcelas');
select testes.sair();

select is((select estado from public.bolao where id = :'bolao'), 'registrado', 'bolão registrado');
select is(interno.primeira_quebra_cadeia(:'bolao'), null, 'cadeia de auditoria íntegra após o registro');

select * from finish();
rollback;
