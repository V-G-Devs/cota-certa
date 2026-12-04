-- F14.1 (integração): avisos gravados por uma RPC de outra fase, como os papéis reais
-- (authenticated com claims, anon, service_role). RLS da caixa, grants e ausência de dado pessoal.
begin;
\ir _apoio/F14_cenarios.psql
select plan(22);
select testes.dar_papel(:'bolao', :'perfil_a', 'participante');
select testes.dar_papel(:'bolao', :'perfil_b', 'participante');

-- RPC de exemplo no molde das próximas fases (security definer, evento e aviso na mesma transação).
create function public.f14_rpc_exemplo(p_bolao_id uuid, p_ref text)
returns int language plpgsql security definer set search_path = '' as $$
declare v_perfil uuid := interno.perfil_atual();
begin
  perform public.registrar_evento(p_bolao_id, 'pagamento_informado', v_perfil, '{}');
  perform interno.enfileirar_aviso((select b.organizador_id from public.bolao b where b.id = p_bolao_id),
    'pagamento_informado', p_bolao_id, 'pagamento:' || p_ref || ':informado',
    pg_catalog.jsonb_build_object('nome', 'Alice T.', 'valor_ct', 5000, 'txid', 'FIRMA26C07'));
  return interno.enfileirar_aviso_membros(p_bolao_id, 'chave_pix_alterada', 'chave:' || p_ref, '{}',
    array['participante'], array[v_perfil]);
end $$;
comment on function public.f14_rpc_exemplo(uuid, text) is 'rpc:autenticado';
grant execute on function public.f14_rpc_exemplo(uuid, text) to authenticated;

-- ponta a ponta: a RPC grava os avisos na própria transação
select testes.entrar_como(:'perfil_a');
select is(public.f14_rpc_exemplo(:'bolao', 'p1'), 1, 'RPC de outra fase enfileira aviso aos membros (menos o ator)');
select is(public.f14_rpc_exemplo(:'bolao', 'p1'), 0, 'Review Focus 1: retentativa da RPC não duplica avisos');
select testes.sair();
select is((select count(*) from public.notificacao where tipo = 'pagamento_informado' and destinatario_id = :'org')::int, 1,
  'Review Focus 1: organizador recebe um aviso só, mesmo com a RPC repetida');
select is((select count(*) from public.notificacao where tipo = 'chave_pix_alterada')::int, 1, 'só o outro participante recebe o alerta');
-- aviso falha → a transação do fato inteira falha (mesma transação)
create function public.f14_rpc_quebrada(p_bolao_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.registrar_evento(p_bolao_id, 'teste_quebrado', null, '{}');
  perform interno.enfileirar_aviso(interno.perfil_atual(), 'pagamento_informado', p_bolao_id, 'x', '{}');
end $$;
grant execute on function public.f14_rpc_quebrada(uuid) to authenticated;
select testes.entrar_como(:'perfil_a');
select throws_ok(format('select public.f14_rpc_quebrada(%L)', :'bolao'), 'P0001', 'parametro_aviso_ausente', 'marcador faltando derruba a RPC');
select testes.sair();
select is((select count(*) from public.evento_auditoria where tipo = 'teste_quebrado')::int, 0, 'evento do fato desfeito junto com o aviso');

-- RLS: cada um lê só os próprios avisos
select interno.enfileirar_aviso(:'perfil_a', 'cota_confirmada', :'bolao', 'pagamento:pa:confirmado') as aviso_a \gset
select interno.enfileirar_aviso(:'perfil_b', 'cota_confirmada', :'bolao', 'pagamento:pb:confirmado') as aviso_b \gset
select testes.entrar_como(:'perfil_a');
select is(array(select id from public.notificacao order by id), array[:'aviso_a']::uuid[], 'A lê só o próprio aviso');
select is((select count(*) from public.notificacao where id = :'aviso_b')::int, 0, 'A não lê o aviso de B pelo id');
select testes.entrar_como(:'perfil_b');
select is((select count(*) from public.notificacao)::int, 2, 'B lê os dois avisos dele (confirmação e alerta)');
select testes.entrar_como(:'org');
select is((select count(*) from public.notificacao)::int, 1, 'organizador lê só o dele');
-- cliente não escreve nem chama interno
select testes.entrar_como(:'perfil_a');
select throws_ok(format($$ insert into public.notificacao (destinatario_id, tipo, referencia, titulo, corpo, link) values (%L, 'cota_confirmada', 'x', 't', 'c', '/l') $$, :'perfil_a'),
  '42501', null, 'authenticated não insere em notificacao');
select throws_ok(format($$ update public.notificacao set lida_em = now() where id = %L $$, :'aviso_a'), '42501', null, 'authenticated não altera notificacao');
select throws_ok(format($$ delete from public.notificacao where id = %L $$, :'aviso_a'), '42501', null, 'authenticated não apaga notificacao');
select throws_ok(format($$ select interno.enfileirar_aviso(%L, 'cota_confirmada', %L, 'y') $$, :'perfil_a', :'bolao'), '42501', null, 'authenticated não chama enfileirar_aviso');
select is((select count(*) from public.modelo_aviso where tipo in ('repasse_contestado', 'chave_premio_pendente', 'rateio_pendente', 'prazo_resgate', 'bolao_encerrado'))::int, 5, 'catálogo inclui os modelos da F12');
select throws_ok($$ update public.modelo_aviso set titulo = 'x' $$, '42501', null, 'authenticated não altera modelos');
-- anon
select testes.entrar_anonimo();
select throws_ok($$ select id from public.notificacao $$, '42501', null, 'anon não lê notificacao');
select throws_ok($$ select tipo from public.modelo_aviso $$, '42501', null, 'anon não lê modelo_aviso');
-- service_role (Edge): sem escrita direta; caminho único é enfileirar_aviso
select testes.entrar_servico();
select throws_ok(format($$ insert into public.notificacao (destinatario_id, tipo, referencia, titulo, corpo, link) values (%L, 'cota_confirmada', 'z', 't', 'c', '/l') $$, :'perfil_a'),
  '42501', null, 'service_role não insere direto em notificacao');
select throws_ok($$ update public.modelo_aviso set titulo = 'x' $$, '42501', null, 'service_role não altera modelos (só migração)');
select testes.sair();
-- nenhum aviso gravado carrega telefone (dado fictício do cenário) nem nome completo de outro perfil
select is((select count(*) from public.notificacao n
  where (n.titulo || n.corpo || n.link) ~ '\+556999999' or (n.titulo || n.corpo) like '%Alice Teste%')::int, 0,
  'sem telefone nem nome completo nos avisos');
select is(array(select column_name::text from information_schema.columns where table_schema = 'public' and table_name = 'notificacao'
  and column_name ~ '(telefone|cpf|chave|params|dados)'), '{}'::text[], 'notificacao não guarda os parâmetros brutos');
select * from finish();
rollback;
