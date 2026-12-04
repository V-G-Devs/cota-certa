begin;
\ir _apoio/F15_cenarios.psql
select plan(5);
select testes.dar_papel(:'b', :'bia', 'participante');
insert into public.participante (bolao_id, perfil_id, nome_curto, status, origem)
values (:'b', :'bruno', 'Bruno', 'ativo', 'app') returning id as bruno_part \gset
insert into public.participante (bolao_id, perfil_id, nome_curto, status, origem)
values (:'b', :'bia', 'Bia', 'ativo', 'app') returning id as bia_part \gset
insert into public.ajuste_cota (bolao_id, tipo, valor_ct, estado, titular_origem_id, chave_fato)
select :'b', tipo, 3000, 'pendente', :'bruno_part', 'f15-origem:' || tipo
  from unnest(array['desistencia', 'devolucao_fora_do_jogo','verificacao',
    'devolucao_cancelamento', 'devolucao_jogo_nao_registrado']) tipo;
insert into public.ajuste_cota (bolao_id, tipo, valor_ct, estado, titular_origem_id, chave_fato)
values (:'b', 'verificacao', 900, 'pendente', :'bia_part', 'f15-bia');
select id as ajuste_cancelamento from public.ajuste_cota where chave_fato = 'f15-origem:devolucao_cancelamento' \gset
select testes.entrar_como(:'carlos');
select bag_eq(format($$select e->>'tipo' from jsonb_array_elements(public.ler_devolucoes(%L::uuid)) e$$, :'b'),
  $$values ('desistencia'),('devolucao_fora_do_jogo'),('verificacao'),('verificacao'),
           ('devolucao_cancelamento'),('devolucao_jogo_nao_registrado')$$,
  'organizador vê as cinco origens e as parcelas dos dois titulares');
select throws_ok(format($$select public.registrar_devolucao(%L,999999,null,'devolucao-acima')$$, :'ajuste_cancelamento'),
  'P0001','valor_excede_devido');
select is((select count(*) from jsonb_array_elements(public.ler_devolucoes(:'b')) e where e ? 'titular_id' and e->>'titular_id' is not null),
  0::bigint, 'organizador não recebe o perfil de outros titulares');
select testes.sair();
select testes.entrar_como(:'bruno');
select is(jsonb_array_length(public.ler_devolucoes(:'b')), 5, 'titular vê as próprias cinco parcelas');
select ok((select bool_and(e->>'titular_id' is not distinct from :'bruno') from jsonb_array_elements(public.ler_devolucoes(:'b')) e),
  'o titular_id é o perfil do próprio titular');
select * from finish();
rollback;
