-- F03.7: execução da exclusão com desvínculo do titular e pg_cron (unitário).
begin;
\ir _apoio/F03_cenarios.psql
select plan(12);
select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
select testes.aceitar_documentos(:'bruno');
select testes.criar_bolao(:'carlos', 'aberto') as b \gset
select testes.criar_bolao(:'bruno', 'rascunho') as rasc \gset
select (select auth_id from public.perfil where id = :'bruno') as bruno_auth \gset
select testes.entrar_como(:'bruno');
select public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-b') as pb \gset
select testes.entrar_como(:'carlos');
select public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-c') as pc \gset
select testes.sair();
select (select auth_id from public.perfil where id = :'carlos') as carlos_auth \gset
-- log de auditoria do GoTrue guarda telefone e IP sem FK para auth.users
insert into auth.audit_log_entries (id, payload, created_at, ip_address) values
  (gen_random_uuid(), json_build_object('actor_id', :'bruno_auth', 'actor_username', '5569999990002', 'action', 'login'), now(), '10.0.0.2'),
  (gen_random_uuid(), json_build_object('actor_id', :'carlos_auth', 'actor_username', '5569999990001', 'action', 'login'), now(), '10.0.0.1');
select is(interno.processar_pedidos_privacidade(), 1, 'só Bruno conclui');
select is((select count(*) from auth.audit_log_entries where payload->>'actor_id' = :'bruno_auth')::int, 0,
  'telefone e IP do titular saem do log de auditoria do Auth');
select is((select count(*) from auth.audit_log_entries where payload->>'actor_id' = :'carlos_auth')::int, 1,
  'log de quem não pediu fica');
select is((select status from public.perfil where id = :'bruno'), 'excluido');
select is((select nome_curto from public.perfil where id = :'bruno'), 'Participante removido');
select is((select count(*) from auth.users where id = :'bruno_auth')::int, 0, 'usuário do Auth apagado');
select is((select count(*) from public.aceite_conta where perfil_id = :'bruno')::int, 2, 'prova de aceite retida');
select is((select estado from public.bolao where id = :'rasc'), 'cancelado');
select is((select estado from public.pedido_privacidade where protocolo = (:'pc'::jsonb)->>'protocolo'), 'agendado', 'Carlos organiza bolão aberto');
-- pedido agendado mais antigo não pode passar na frente de um pedido novo (prazo de 30 dias)
update public.pedido_privacidade set confirmado_em = now() - interval '200 days' where protocolo = (:'pc'::jsonb)->>'protocolo';
select testes.criar_usuario('+5569999990003', 'Ana P.') as ana \gset
select testes.entrar_como(:'ana');
select public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-a') as pa \gset
select testes.sair();
select is(interno.processar_pedidos_privacidade(1), 1, 'com limite 1, o pedido novo da Ana vem antes do agendado antigo');
update public.bolao set estado = 'encerrado' where id = :'b';
select is(interno.processar_pedidos_privacidade(), 1, 'obrigação encerrada libera');
select ok(exists(select 1 from cron.job where jobname = 'processar_pedidos_privacidade' and schedule = '*/15 * * * *'));
select * from finish();
rollback;
