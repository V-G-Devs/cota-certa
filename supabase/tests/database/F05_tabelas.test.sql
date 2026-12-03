-- F05.1: tabelas de participação, cotas livres na publicação, contagens reais e limite de tentativas.
begin;
\ir _apoio/F05_cenarios.psql
select plan(18);
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org') as b \gset
select is(public.ler_painel(:'b')->'contagens'->>'livres', '40', 'painel conta cotas reais');
select is(public.ler_painel(:'b')->'contagens'->>'em_oferta', '0', 'contagens com em_oferta');
select throws_ok('select * from public.reserva', '42501', null, 'cliente não lê reserva');
select throws_ok('select * from public.cota', '42501', null, 'cliente não lê cota');
select throws_ok('select * from public.participante_privado', '42501', null, 'cliente não lê participante_privado');
select testes.sair();
select is((select count(*)::int from cota where bolao_id = :'b' and estado = 'livre'), 40, '40 cotas livres');
select results_eq(format('select min(numero), max(numero), min(valor_ct) from cota where bolao_id = %L', :'b'),
  $$values (1, 40, 2500::bigint)$$, 'numeradas 1 a 40 com R$ 25');
select is(interno.consumir_limite('ip:x', 2, interval '10 minutes'), true, '1ª');
select is(interno.consumir_limite('ip:x', 2, interval '10 minutes') and not interno.consumir_limite('ip:x', 2, interval '10 minutes'), true, '3ª estoura');
select is(interno.consumir_limite('ip:y', 2, interval '10 minutes'), true, 'outra chave conta à parte');
-- cotas disponíveis descontam ofertas da fila
select testes.entrar_servico();
select is(interno.cotas_disponiveis(:'b'), 40, 'disponíveis = livres');
select testes.sair();
insert into participante (bolao_id, nome_curto, status, origem) values (:'b', 'Fila F.', 'na_fila', 'presencial') returning id as pf \gset
insert into fila_entrada (bolao_id, participante_id, motivo, quantidade, estado, oferta_ate)
values (:'b', :'pf', 'lotacao', 3, 'ofertada', now() + interval '6 hours');
select is(interno.cotas_disponiveis(:'b'), 37, 'oferta segura as cotas');
select is((interno.contagens_cotas(:'b')->>'em_oferta')::int, 3, 'em_oferta');
select throws_ok(format($$insert into fila_entrada (bolao_id, participante_id, motivo, quantidade, estado) values (%L, %L, 'lotacao', 1, 'aguardando')$$, :'b', :'pf'),
  '23505', null, 'uma entrada ativa por participante');
select throws_ok(format($$insert into cota (bolao_id, numero, estado, valor_ct) values (%L, 1, 'livre', 2500)$$, :'b'), '23505', null, 'número único por bolão');
-- fora do Realtime e RLS ligado
select is(array(select t from unnest(array['participante','participante_privado','fila_entrada','reserva','cota','aceite_combinado','verificacao_cota']) t
  where exists (select 1 from pg_publication_tables pt where pt.pubname = 'supabase_realtime' and pt.tablename = t)), '{}'::text[], 'fora do Realtime');
select is(array(select c.relname::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relname in ('participante','participante_privado','fila_entrada','reserva','cota','aceite_combinado','verificacao_cota')
    and not c.relrowsecurity), '{}'::text[], 'RLS ligado');
select ok(not has_function_privilege('authenticated', 'interno.consumir_limite(text,int,interval)', 'EXECUTE')
  and has_function_privilege('service_role', 'interno.consumir_limite(text,int,interval)', 'EXECUTE'), 'consumir_limite só serviço');
select * from finish();
rollback;
