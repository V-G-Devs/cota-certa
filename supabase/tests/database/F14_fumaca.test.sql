-- F14 (fumaça): depois de `supabase db reset`, a caixa de avisos existe, o catálogo está semeado
-- e um aviso de ponta a ponta é gravado.
begin;
select plan(21);
select has_table('public'::name, t::name) from unnest(array['notificacao', 'modelo_aviso']) t;
select has_function('interno', 'formatar_centavos', array['bigint']);
select has_function('interno', 'renderizar_aviso', array['text', 'jsonb', 'text']);
select has_function('interno', 'enfileirar_aviso', array['uuid', 'text', 'uuid', 'text', 'jsonb', 'timestamp with time zone']);
select has_function('interno', 'enfileirar_aviso_membros', array['uuid', 'text', 'text', 'jsonb', 'text[]', 'uuid[]']);
select is((select count(*) from public.modelo_aviso where tipo in ('repasse_contestado', 'chave_premio_pendente', 'rateio_pendente', 'prazo_resgate', 'bolao_encerrado'))::int, 5, 'catálogo inclui os modelos da F12');
select ok(exists (select 1 from public.modelo_aviso where tipo = 'cota_confirmada'), 'modelo cota_confirmada presente');
select is(interno.formatar_centavos(123456), 'R$ 1.234,56', 'formatação de dinheiro responde');
select has_function('public', f, 'RPC da caixa: ' || f) from unnest(array['listar_avisos', 'marcar_notificacao_lida',
  'registrar_dispositivo', 'remover_dispositivo']) f;
select has_function('interno', f, 'entrega e lembretes: ' || f) from unnest(array['lote_push_pendente', 'registrar_resultado_push',
  'disparar_envio_push', 'executar_lembretes']) f;
select is(array(select jobname::text from cron.job where jobname in ('entregar-avisos', 'lembretes') and active order by 1),
  array['entregar-avisos', 'lembretes'], 'jobs de entrega e de lembretes ativos');
\ir _apoio/F14_cenarios.psql
select isnt(interno.enfileirar_aviso(:'perfil_a', 'cota_confirmada', :'bolao', 'fumaca:1'), null, 'enfileirar_aviso grava');
select testes.entrar_como(:'perfil_a');
select is((select titulo from public.notificacao), 'Cota confirmada no Bolão da Firma', 'destinatário lê o aviso');
select testes.sair();
select is(interno.enfileirar_aviso_membros(:'bolao', 'bolao_cancelado', 'fumaca:2', '{"motivo":"teste"}', array['organizador']), 1,
  'enfileirar_aviso_membros responde');
select * from finish();
rollback;
