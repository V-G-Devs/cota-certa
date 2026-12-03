-- F06.1: tabelas de pagamento, pagamento_cota, ajuste_cota e ciencia_chave_pix com RLS fechada.
begin;
\ir _apoio/F06_cenarios.psql
select plan(12);

select has_table('public', 'pagamento', 'pagamento existe');
select has_table('public', 'pagamento_cota', 'pagamento_cota existe');
select has_table('public', 'ajuste_cota', 'ajuste_cota existe');
select has_table('public', 'ciencia_chave_pix', 'ciencia_chave_pix existe');
select col_type_is('public', 'pagamento', 'valor_esperado_ct', 'bigint', 'dinheiro em bigint');
select ok((select relrowsecurity from pg_class where oid = 'public.pagamento'::regclass), 'RLS ligada em pagamento');

-- participante B não lê o pagamento de A; cliente não insere; A vê o próprio pagamento
select testes.cenario_pagamento_informado() as c \gset
select testes.entrar_como((:'c'::jsonb ->> 'perfil_b')::uuid);
select is((select count(*) from public.pagamento)::int, 0, 'B não vê pagamento de A');
select throws_ok($$ insert into public.pagamento(bolao_id) values (gen_random_uuid()) $$, '42501', null, 'cliente não insere');
select testes.entrar_como((:'c'::jsonb ->> 'perfil_a')::uuid);
select is((select count(*) from public.pagamento)::int, 1, 'A vê o próprio pagamento');
select testes.sair();

-- uma alocação ativa por cota (mesmo em pagamentos distintos)
insert into public.pagamento (bolao_id, reserva_id, meio, estado, valor_esperado_ct)
values ((:'c'::jsonb ->> 'bolao')::uuid, (:'c'::jsonb ->> 'reserva')::uuid, 'pix_chave', 'aguardando', 5000)
returning id as pag2 \gset
select throws_ok(
  format($$ insert into public.pagamento_cota select %L::uuid, cota_id, valor_alocado_ct, true from public.pagamento_cota limit 1 $$, :'pag2'),
  '23505', null, 'uma alocação ativa por cota'
);

select ok(
  not exists(
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime'
       and tablename in ('pagamento', 'pagamento_cota', 'ajuste_cota', 'ciencia_chave_pix')
  ),
  'fora do realtime'
);
select ok(not has_schema_privilege('authenticated', 'interno', 'USAGE'), 'RF4: interno fechado a authenticated');

select * from finish();
rollback;
