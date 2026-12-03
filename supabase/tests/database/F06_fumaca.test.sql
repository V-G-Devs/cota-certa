-- F06 fumaça: confere todas as tabelas, as 9 RPCs rpc:autenticado e o job pg_cron da fase F06.
begin;
select plan(6);

select has_table('public', 'pagamento', 'tabela pagamento existe');
select has_table('public', 'pagamento_cota', 'tabela pagamento_cota existe');
select has_table('public', 'ajuste_cota', 'tabela ajuste_cota existe');
select has_table('public', 'ciencia_chave_pix', 'tabela ciencia_chave_pix existe');

select is(
  (select count(*)::int
     from pg_proc p
     join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and obj_description(p.oid, 'pg_proc') = 'rpc:autenticado'
      and p.proname in (
        'informar_pagamento',
        'conciliar_pagamentos_manuais',
        'alterar_recebedor_pix',
        'confirmar_aviso_pix',
        'registrar_desistencia',
        'registrar_devolucao',
        'transferir_cota',
        'listar_pessoas',
        'gerar_texto_lembrete'
      )),
  9,
  'as 9 RPCs públicas da F06 estão marcadas com rpc:autenticado'
);

select ok(
  exists (select 1 from cron.job where jobname = 'expirar-reservas'),
  'job expirar-reservas existe no pg_cron'
);

select * from finish();
rollback;
