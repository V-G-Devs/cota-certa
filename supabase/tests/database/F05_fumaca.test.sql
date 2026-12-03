-- F05 (fumaça): depois de `supabase db reset`, convite e reserva subiram inteiros e o básico responde.
begin;
\ir _apoio/F05_cenarios.psql
select plan(35);
-- tabelas da fase
select has_table('public'::name, t::name)
  from unnest(array['participante', 'participante_privado', 'fila_entrada', 'reserva', 'cota', 'aceite_combinado',
                    'verificacao_cota']) t;
select has_table('interno'::name, 'limite_tentativa'::name);
-- RPCs do app e o serviço das Edges
select has_function('public', f, a) from (values
  ('reservar_cotas', array['text','integer','text','text','boolean','integer','text']),
  ('aceitar_combinados', array['uuid','integer','boolean']),
  ('entrar_fila', array['text','integer','text','boolean','integer']),
  ('aceitar_oferta_vaga', array['uuid','integer','integer','text','text']), ('sair_da_fila', array['uuid']),
  ('configurar_aprovacao', array['uuid','boolean']), ('listar_pedidos_entrada', array['uuid']),
  ('decidir_entrada', array['uuid','boolean','text']), ('rotacionar_convite', array['uuid']),
  ('reservar_presencial', array['uuid','text','integer','boolean','text']),
  ('convidar_coorganizador', array['uuid']), ('aceitar_coorganizacao', array['text']),
  ('remover_coorganizador', array['uuid']), ('servico_obter_convite', array['text','uuid','text'])) x(f, a);
-- funções internas que a F06 e a F13 consomem
select has_function('interno', f, a) from (values
  ('resumo_convite', array['text','uuid']), ('cotas_disponiveis', array['uuid']),
  ('consumir_limite', array['text','integer','interval']), ('garantir_participante', array['uuid','uuid','text','text']),
  ('alocar_reserva', array['uuid','uuid','integer','text']), ('token_verificacao_cota', array['uuid']),
  ('revogar_verificacao_cota', array['uuid']), ('ofertar_vaga', array['uuid'])) x(f, a);
select is((select count(*)::int from cron.job where jobname in ('limpar_limites', 'processar_fila')), 2, 'jobs da fila e dos limites agendados');
select is((select count(*)::int from public.modelo_aviso where tipo in ('vaga_lista_espera', 'pedido_aprovacao', 'entrada_decidida')), 3,
  'modelos de aviso da fase');
-- ponta a ponta mínima: publicar → convite pelo serviço → reservar → contagem
select pg_temp.usuario('fumaca') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org', 10, 4) as b \gset
select testes.sair();
select codigo as cod from convite where bolao_id = :'b' and finalidade = 'participacao' \gset
select pg_temp.participante_apto('ana') as ana \gset
select testes.entrar_como(:'ana');
select is(jsonb_array_length(public.reservar_cotas(:'cod', 2, 'Ana Paula', null, true, 1, 'fumaca-f05')->'numeros'), 2, 'reserva 2 cotas');
select testes.entrar_servico();
select is(public.servico_obter_convite(lower(:'cod'), null, 'fumaca-ip')->'contagens'->>'disponiveis', '8', 'convite pelo serviço com 8 disponíveis');
select testes.sair();
select is(interno.primeira_quebra_cadeia(:'b'), null, 'cadeia de hash da auditoria válida');
select * from finish();
rollback;
