-- F09.1: registro_jogo versionado e imutável, interno.registro_vigente e interno.tem_aposta_registrada.
begin;
\ir _apoio/F09_cenarios.psql
select plan(14);

select pg_temp.bolao_montado(8, 2) as bolao_montado_sem_registro \gset
select organizador_id as organizador from public.bolao where id = :'bolao_montado_sem_registro' \gset
select pg_temp.jogo_da_ordem(:'bolao_montado_sem_registro', 1) as jogo1 \gset
select pg_temp.jogo_da_ordem(:'bolao_montado_sem_registro', 2) as jogo2 \gset

select has_table('public','registro_jogo','tabela');
select is(interno.tem_aposta_registrada(:'bolao_montado_sem_registro'), false, 'sem registro, sem aposta');

insert into public.registro_jogo (jogo_id, versao, status, volante, registrado_em, declarado_em, ator_id)
values (:'jogo1', 1, 'registrado', 1, '2026-12-31 09:00-03', '2026-12-31 09:00-03', :'organizador');

select throws_ok($$ update public.registro_jogo set status = 'registrado' $$, 'P0001', 'item_selado_imutavel', 'versões não mudam');
select throws_ok($$ delete from public.registro_jogo $$, 'P0001', 'item_selado_imutavel', 'versões não se apagam');
select is(interno.tem_aposta_registrada(:'bolao_montado_sem_registro'), true, 'registrado conta como aposta');

select throws_ok(
  format($$ insert into public.registro_jogo (jogo_id, versao, status, declarado_em, ator_id)
            values (%L, 2, 'perdido', now(), %L) $$, :'jogo1', :'organizador'),
  '23514', null, 'status fora da lista recusado');
select throws_ok(
  format($$ insert into public.registro_jogo (jogo_id, versao, status, declarado_em, ator_id)
            values (%L, 1, 'desfeito', now(), %L) $$, :'jogo1', :'organizador'),
  '23505', null, 'mesma versão do mesmo jogo não se repete');

-- correção acrescenta versão: a vigente é a maior
insert into public.registro_jogo (jogo_id, versao, status, volante, dezenas_reais, custo_real_ct, declarado_em, motivo, ator_id)
values (:'jogo1', 2, 'corrigido', 1, '{4,10,17,22,44,55}', 600, '2026-12-31 10:00-03', 'Atendente digitou 22', :'organizador');
select is((select (versao, status, dezenas_efetivas) from interno.registro_vigente where jogo_id = :'jogo1'),
  (2, 'corrigido'::text, '{4,10,17,22,44,55}'::smallint[]), 'vigente = última versão, dezenas reais');
select is((select count(*) from interno.registro_vigente where jogo_id = :'jogo2'), 0::bigint, 'jogo sem versão não aparece');

insert into public.registro_jogo (jogo_id, versao, status, declarado_em, ator_id)
values (:'jogo1', 3, 'desfeito', '2026-12-31 10:30-03', :'organizador');
select is((select dezenas_efetivas from interno.registro_vigente where jogo_id = :'jogo1'),
  (select dezenas from public.jogo where id = :'jogo1'), 'desfeito volta às dezenas planejadas');
select is(interno.tem_aposta_registrada(:'bolao_montado_sem_registro'), false, 'desfeito não conta como aposta');

-- segurança: RLS ligada e nada para o cliente
select ok((select relrowsecurity from pg_class where oid = 'public.registro_jogo'::regclass), 'RLS ligada');
select ok(not has_table_privilege('authenticated', 'public.registro_jogo', 'SELECT,INSERT,UPDATE,DELETE')
      and not has_table_privilege('anon', 'public.registro_jogo', 'SELECT,INSERT,UPDATE,DELETE'), 'cliente não lê nem escreve');
select ok(not has_table_privilege('authenticated', 'interno.registro_vigente', 'SELECT')
      and not has_function_privilege('authenticated', 'interno.tem_aposta_registrada(uuid)', 'EXECUTE'), 'view e função internas fechadas');

select * from finish();
rollback;
