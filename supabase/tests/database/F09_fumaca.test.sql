-- F09 fumaça: tabela e view da fase, 4 RPCs rpc:autenticado com search_path vazio, internas fechadas
-- ao cliente, job pg_cron dos alertas de 31/12, modelos de aviso, tipo de ajuste e configuração do seed
-- (volantes e horários de 31/12 pela configuração, D-15).
begin;
select plan(10);

select has_table('public', 'registro_jogo', 'tabela public.registro_jogo existe');
select has_view('interno', 'registro_vigente', 'view interno.registro_vigente existe');

select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and obj_description(p.oid, 'pg_proc') = 'rpc:autenticado'
      and p.prosecdef and p.proconfig @> array['search_path=""']
      and p.proname in ('ler_folha_registro', 'marcar_registro_jogo', 'corrigir_registro_jogo', 'concluir_registro')),
  4, 'as 4 RPCs da F09 são security definer, rpc:autenticado e search_path vazio');

select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in ('ler_folha_registro', 'marcar_registro_jogo', 'corrigir_registro_jogo', 'concluir_registro')
      and (has_function_privilege('anon', p.oid, 'EXECUTE') or not has_function_privilege('authenticated', p.oid, 'EXECUTE'))),
  0, 'RPCs da F09 só para authenticated');

select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'interno'
      and p.proname in ('distribuir_maior_resto', 'tem_aposta_registrada', 'marcar_registro_nao_declarado',
                        'alertar_registro_pendente', 'exigir_registro_declarado', 'jogo_selado_para_registro',
                        'resumo_registro_jogo', 'dados_alerta_registro', 'bloquear_alteracao_registro')
      and (has_function_privilege('anon', p.oid, 'EXECUTE') or has_function_privilege('authenticated', p.oid, 'EXECUTE'))),
  0, 'funções internas da F09 fechadas ao cliente');

select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'interno'
      and p.proname in ('distribuir_maior_resto', 'tem_aposta_registrada', 'marcar_registro_nao_declarado',
                        'alertar_registro_pendente', 'exigir_registro_declarado')
      and not coalesce(p.proconfig @> array['search_path=""'], false)),
  0, 'internas da F09 com search_path vazio');

select is((select count(*)::int from cron.job where jobname = 'alertar_registro' and schedule = '* * * * *'
            and command !~* '(bearer|token|secret|http)'),
  1, 'job alertar_registro a cada minuto, sem segredo no comando');

select is((select count(*)::int from public.modelo_aviso
            where tipo in ('registro_concluido', 'jogos_nao_registrados', 'jogo_corrigido', 'registro_pendente')),
  4, 'modelos de aviso da F09 presentes');

select ok(pg_get_constraintdef((select oid from pg_constraint where conname = 'ajuste_cota_tipo_check'))
  ~ 'devolucao_jogo_nao_registrado', 'ajuste_cota aceita devolucao_jogo_nao_registrado');

select ok(
  (select (limites_canal #>> '{loterica,jogos_por_volante}')::int > 0
      and politicas_prazo ? 'limite_registro' and politicas_prazo ? 'aviso_registro_desde'
      and politicas_prazo ? 'alerta_equipe_registro'
     from public.config_loteria where modalidade = 'megasena' and versao = 1),
  'seed da Virada com volantes e horários de 31/12 na configuração');

select * from finish();
rollback;
