-- F08 fumaça: tabelas da fase, 6 RPCs rpc:autenticado, funções internas fechadas ao cliente
-- e os 4 jobs pg_cron agendados em '* * * * *' sem segredo no comando.
begin;
select plan(9);

select has_table('public', 'fechamento', 'tabela public.fechamento existe');
select has_table('public', 'cota_elegivel', 'tabela public.cota_elegivel existe');
select has_table('public', 'lista_jogos', 'tabela public.lista_jogos existe');
select has_table('public', 'jogo', 'tabela public.jogo existe');

select is(
  (select count(*)::int
     from pg_proc p
     join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and obj_description(p.oid, 'pg_proc') = 'rpc:autenticado'
      and p.proname in (
        'fechar_bolao',
        'selar_lista',
        'cancelar_bolao',
        'ler_fechamento',
        'ler_lista_selada',
        'ler_devolucoes'
      )),
  6,
  'as 6 RPCs públicas novas da F08 estão marcadas com rpc:autenticado'
);

select is(
  (select count(*)::int
     from cron.job
    where jobname in ('fechar_boloes', 'finalizar_conciliacoes', 'selar_no_limite', 'repedir_montagens')
      and schedule = '* * * * *'),
  4,
  'os 4 jobs pg_cron da F08 estão agendados em * * * * *'
);

select ok(
  not exists (
    select 1
      from cron.job
     where jobname in ('fechar_boloes', 'finalizar_conciliacoes', 'selar_no_limite', 'repedir_montagens')
       and command ~* '(bearer|token|secret|http)'
  ),
  'nenhum comando de cron.job da F08 contém token ou URL'
);

select ok(
  not has_function_privilege('anon', 'interno.montar_jogos(uuid,text,bytea,jsonb)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'interno.montar_jogos(uuid,text,bytea,jsonb)', 'EXECUTE')
  and has_function_privilege('service_role', 'interno.montar_jogos(uuid,text,bytea,jsonb)', 'EXECUTE'),
  'interno.montar_jogos fechada ao cliente e liberada a service_role'
);

select ok(
  exists (select 1 from public.modelo_aviso where tipo = 'selo_impossivel_sem_jogos'),
  'modelo_aviso selo_impossivel_sem_jogos presente'
);

select * from finish();
rollback;
