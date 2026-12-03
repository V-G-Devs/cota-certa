-- F07.1: tabela public.sugestao com RLS do próprio participante (Review Focus 1, L-33).
begin;
\ir _apoio/F07_cenarios.psql
select plan(12);

select has_table('public', 'sugestao', 'sugestao existe');
select ok((select relrowsecurity from pg_class where oid = 'public.sugestao'::regclass), 'RLS ligada em sugestao');
select ok(
  not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'sugestao'
  ),
  'sugestao fora do realtime'
);

select testes.bolao_sugestoes() as c \gset
select (:'c'::jsonb ->> 'bolao')::uuid as bolao,
       (:'c'::jsonb ->> 'organizador')::uuid as organizador,
       (:'c'::jsonb ->> 'coorganizador')::uuid as coorganizador,
       (:'c'::jsonb ->> 'perfil_a')::uuid as perfil_a,
       (:'c'::jsonb ->> 'perfil_b')::uuid as perfil_b \gset

-- A lê só a própria linha (apesar de haver 6 linhas na tabela)
select testes.entrar_como(:'perfil_a');
select is((select count(*) from public.sugestao)::int, 1, 'A lê só a própria');

-- Review Focus 1 (L-33): organizador e co-organizador nunca leem sugestões de outros
select testes.entrar_como(:'organizador');
select is((select count(*) from public.sugestao)::int, 0, 'RF1: organizador não lê sugestões (L-33)');
select throws_ok($$ update public.sugestao set dezenas = '{1}' $$, '42501', null, 'cliente não escreve por update');
select throws_ok($$ insert into public.sugestao(bolao_id, participante_id, dezenas) values (gen_random_uuid(), gen_random_uuid(), '{1}') $$, '42501', null, 'cliente não escreve por insert');
select throws_ok($$ delete from public.sugestao $$, '42501', null, 'cliente não apaga');

select testes.entrar_como(:'coorganizador');
select is((select count(*) from public.sugestao)::int, 0, 'RF1: co-organizador não lê sugestões (L-33)');

-- anon não lê nem escreve
select testes.entrar_anonimo();
select throws_ok($$ select count(*) from public.sugestao $$, '42501', null, 'anon não lê sugestao');

select testes.sair();

-- check: no máximo 6 dezenas e coerência com surpresinha
select throws_ok(
  $$ insert into public.sugestao(bolao_id, participante_id, dezenas)
     select bolao_id, participante_id, '{1,2,3,4,5,6,7}' from public.sugestao limit 1 $$,
  '23514', null, 'no máximo 6 dezenas'
);

select throws_ok(
  $$ insert into public.sugestao(bolao_id, participante_id, dezenas, surpresinha)
     select bolao_id, participante_id, '{1,2}', true from public.sugestao limit 1 $$,
  '23514', null, 'surpresinha exige dezenas nulas'
);

select * from finish();
rollback;
