-- F07 fumaça: tabela public.sugestao, 2 RPCs rpc:autenticado e interno.ranking_sugestoes fechada ao cliente.
begin;
select plan(4);

select has_table('public', 'sugestao', 'tabela public.sugestao existe');

select is(
  (select count(*)::int
     from pg_proc p
     join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and obj_description(p.oid, 'pg_proc') = 'rpc:autenticado'
      and p.proname in ('salvar_sugestao', 'ler_resumo_sugestoes')),
  2,
  'as 2 RPCs públicas da F07 estão marcadas com rpc:autenticado'
);

select has_function('interno', 'ranking_sugestoes', array['uuid'], 'interno.ranking_sugestoes existe');

select ok(
  not has_function_privilege('anon', 'interno.ranking_sugestoes(uuid)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'interno.ranking_sugestoes(uuid)', 'EXECUTE')
  and has_function_privilege('service_role', 'interno.ranking_sugestoes(uuid)', 'EXECUTE'),
  'interno.ranking_sugestoes sem grant ao cliente e liberada a service_role'
);

select * from finish();
rollback;
