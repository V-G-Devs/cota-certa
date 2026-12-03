-- F03.7 (integração): o que é apagado e o que fica (D-14.7), evento do cancelamento sem dado pessoal,
-- co-organização desfeita, sessões revogadas, falha isolada por pedido e consulta depois da exclusão.
begin;
\ir _apoio/F03_cenarios.psql
select plan(23);
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
select testes.criar_usuario('+5569999990003', 'Ana P.') as ana \gset
select testes.criar_bolao(:'carlos', 'encerrado', 'Bolão Antigo') as antigo \gset
select testes.dar_papel(:'antigo', :'bruno', 'participante');
select testes.criar_bolao(:'carlos', 'aberto', 'Bolão da Firma 2026') as b \gset
select testes.dar_papel(:'b', :'bruno', 'coorganizador');
select testes.criar_bolao(:'bruno', 'rascunho', 'Rascunho do Bruno') as rasc \gset
select (select auth_id from public.perfil where id = :'bruno') as bruno_auth \gset
insert into auth.sessions (id, user_id, created_at, updated_at) values (gen_random_uuid(), :'bruno_auth', now(), now());
select interno.enfileirar_aviso(:'bruno', 'reserva_expirada', :'b', 'f03-exclusao', '{}'::jsonb);
select testes.entrar_como(:'bruno');
select public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-bruno') as pb \gset
select testes.entrar_como(:'ana');
select public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-ana') as pa \gset
select testes.sair();
-- falha simulada no pedido da Ana (desfeita no rollback do teste)
create function testes.f03_falha_simulada() returns trigger language plpgsql as $$
begin raise exception 'falha simulada'; end $$;
select format('create trigger f03_falha_simulada before update on public.perfil for each row when (old.id = %L) execute function testes.f03_falha_simulada()', :'ana') \gexec
select is(interno.processar_pedidos_privacidade(), 1, 'Bruno conclui apesar da falha da Ana');
select is((select estado from public.pedido_privacidade where protocolo = (:'pa'::jsonb)->>'protocolo'), 'solicitado', 'pedido da Ana continua pendente');
select ok((select ultima_falha like '%falha simulada%' and ultima_falha_em is not null from public.pedido_privacidade where protocolo = (:'pa'::jsonb)->>'protocolo'), 'falha registrada no pedido');
select is((select status from public.perfil where id = :'ana'), 'exclusao_solicitada', 'nada da Ana foi apagado pela metade');
drop trigger f03_falha_simulada on public.perfil;
-- o que some
select is((select nome from public.perfil where id = :'bruno'), null, 'nome apagado');
select is((select auth_id from public.perfil where id = :'bruno'), null, 'vínculo com o Auth desfeito');
select is((select count(*) from auth.sessions where user_id = :'bruno_auth')::int, 0, 'sessões revogadas');
select is((select count(*) from auth.users where phone = '+5569999990002')::int, 0, 'telefone apagado');
select is((select ativo from public.bolao_papel where bolao_id = :'b' and perfil_id = :'bruno' and papel = 'coorganizador'), false, 'co-organização desfeita');
select is((select count(*) from public.notificacao where destinatario_id = :'bruno')::int, 0, 'caixa de avisos do titular apagada (F14)');
-- o que fica
select is((select ativo from public.bolao_papel where bolao_id = :'antigo' and perfil_id = :'bruno'), true, 'histórico do bolão encerrado preservado');
select is((select count(*) from public.aceite_conta where perfil_id = :'bruno')::int, 0, 'Bruno nunca aceitou: nada retido');
select is((select retido from public.pedido_privacidade where protocolo = (:'pb'::jsonb)->>'protocolo'), '["aceites_de_documentos","historico_dos_boloes"]'::jsonb, 'retido registrado');
select ok((select concluido_em is not null from public.pedido_privacidade where protocolo = (:'pb'::jsonb)->>'protocolo'), 'concluido_em');
-- rascunho cancelado com evento sem dado pessoal
select is((select cancelado_motivo from public.bolao where id = :'rasc'), 'conta_excluida');
select is((select dados_publicaveis from public.evento_auditoria where bolao_id = :'rasc' and tipo = 'bolao_cancelado'), '{"motivo": "conta_excluida"}'::jsonb, 'evento bolao_cancelado');
select is(interno.primeira_quebra_cadeia(:'rasc'), null::bigint, 'cadeia íntegra');
-- consulta pública depois da exclusão (o recibo é a única chave)
select testes.entrar_anonimo();
select is(public.consultar_pedido_privacidade((:'pb'::jsonb)->>'protocolo', (:'pb'::jsonb)->>'recibo')->>'estado', 'concluido', 'consulta após apagar a conta');
select testes.sair();
-- repetir não refaz nada; Ana conclui sem a falha
select is(interno.processar_pedidos_privacidade(), 1, 'Ana conclui na rodada seguinte');
select is(interno.processar_pedidos_privacidade(), 0, 'nada pendente');
select is(interno.executar_exclusao(((select id from public.pedido_privacidade where protocolo = (:'pb'::jsonb)->>'protocolo'))), 'concluido', 'executar de novo é inofensivo');
-- grants e job sem segredo
select ok(not has_function_privilege('authenticated', 'interno.processar_pedidos_privacidade(integer)', 'EXECUTE')
  and not has_function_privilege('service_role', 'interno.desvincular_titular(uuid)', 'EXECUTE'), 'funções de execução fechadas');
select is((select command from cron.job where jobname = 'processar_pedidos_privacidade'), 'select interno.processar_pedidos_privacidade()', 'job sem segredo no texto');
select * from finish();
rollback;
