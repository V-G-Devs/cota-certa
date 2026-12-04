begin;
\ir _apoio/F14_cenarios.psql
select plan(12);
select interno.enfileirar_aviso(:'perfil_a', 'cota_confirmada', :'bolao', 'a:1') as aviso_a1 \gset
select interno.enfileirar_aviso(:'perfil_a', 'cota_confirmada', :'bolao', 'a:2', '{}', now() - interval '1 minute') as aviso_a2 \gset
select interno.enfileirar_aviso(:'perfil_a', 'cota_confirmada', :'bolao', 'a:3', '{}', now() + interval '1 day');
select interno.enfileirar_aviso(:'perfil_b', 'cota_confirmada', :'bolao', 'b:1') as aviso_b1 \gset
select testes.entrar_como(:'perfil_a');
select is((public.listar_avisos()->>'nao_lidas')::int, 2, 'duas não lidas de A');
select is(jsonb_array_length(public.listar_avisos()->'itens'), 2, 'aviso agendado não aparece');
select is(public.listar_avisos(p_limite => 1)#>>'{itens,0,id}', :'aviso_a1', 'aviso mais recente primeiro');
select is(public.listar_avisos((public.listar_avisos(p_limite => 1)->>'proximo_cursor')::timestamptz, 1)#>>'{itens,0,id}', :'aviso_a2', 'cursor devolve o aviso anterior');
select isnt(public.marcar_notificacao_lida(:'aviso_a1'), null, 'marca');
select is(public.marcar_notificacao_lida(:'aviso_a1'), (select lida_em from public.notificacao where id = :'aviso_a1'), 'idempotente');
select is((public.listar_avisos()->>'nao_lidas')::int, 1, 'contador reflete a leitura');
select throws_ok(format('select public.marcar_notificacao_lida(%L)', :'aviso_b1'), 'P0001', 'aviso_inexistente', 'Review Focus 2: aviso de outra pessoa');
select throws_ok($$select public.marcar_notificacao_lida('00000000-0000-0000-0000-000000000000')$$, 'P0001', 'aviso_inexistente', 'Review Focus 2: erro indistinguível');
select is((select count(*) from public.notificacao)::int, 3, 'RLS só devolve as linhas de A');
select testes.entrar_anonimo();
select throws_ok('select public.listar_avisos()', '42501', null, 'anon não usa a caixa');
select testes.sair();
select ok(exists (select from pg_catalog.pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'notificacao'), 'publicação Realtime da caixa');
select * from finish();
rollback;
