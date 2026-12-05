-- F17.7: painel de saúde da operação (interno.saude_operacao) e alerta a cada 5 min (alerta_saude).
begin;
select plan(43);
\ir _apoio/F17_cenarios.psql

select has_function('interno', 'saude_operacao', array[]::text[], 'saude_operacao existe');
select function_returns('interno', 'saude_operacao', array[]::text[], 'jsonb', 'saude_operacao devolve jsonb');
select ok((select prosecdef from pg_proc where oid = 'interno.saude_operacao()'::regprocedure),
  'saude_operacao é security definer');
select ok((select 'search_path=""' = any (proconfig) from pg_proc where oid = 'interno.saude_operacao()'::regprocedure),
  'saude_operacao fixa search_path vazio');

-- Grants.
select ok(not has_function_privilege('anon', 'interno.saude_operacao()', 'EXECUTE'), 'anon sem EXECUTE');
select ok(not has_function_privilege('authenticated', 'interno.saude_operacao()', 'EXECUTE'), 'authenticated sem EXECUTE');
select ok(has_function_privilege('cota_equipe', 'interno.saude_operacao()', 'EXECUTE'), 'cota_equipe com EXECUTE');
select ok(has_function_privilege('service_role', 'interno.saude_operacao()', 'EXECUTE'), 'service_role com EXECUTE');
select ok(not has_function_privilege('authenticated', 'interno.alertar_saude_operacao()', 'EXECUTE')
  and not has_function_privilege('anon', 'interno.alertar_saude_operacao()', 'EXECUTE'),
  'alerta não é chamável pelo cliente');
select ok(not has_table_privilege('anon', 'interno.cron_job_visto', 'SELECT')
  and not has_table_privilege('authenticated', 'interno.cron_job_visto', 'SELECT')
  and not has_table_privilege('service_role', 'interno.cron_job_visto', 'SELECT')
  and (select relrowsecurity from pg_class where oid = 'interno.cron_job_visto'::regclass),
  'cron_job_visto fechada aos clientes e com RLS');

-- Banco limpo.
select is((interno.saude_operacao()->>'ok')::bool, true, 'banco limpo está ok');
select is(
  (select array_agg(k order by k) from jsonb_object_keys(interno.saude_operacao()) k),
  array['avisos_atrasados', 'conciliacoes_atrasadas', 'cron_atrasados', 'cron_falhas_1h', 'cron_inativos',
        'fechamentos_atrasados', 'montados_31_12', 'ocorrencias_criticas_abertas', 'ok', 'selos_atrasados',
        'webhooks_contrato_divergente', 'webhooks_erro', 'webhooks_quarentena'],
  'campos do painel');
select is((interno.saude_operacao()->>'webhooks_erro')::int + (interno.saude_operacao()->>'webhooks_quarentena')::int, 0,
  'sem entrada_webhook (F16.6 pendente) os webhooks contam zero');

-- Bolão aberto com fechamento vencido há 10 min.
select pg_temp.f17_atrasar_fechamento(:'b');
select is((interno.saude_operacao()->>'fechamentos_atrasados')::int, 1, 'fechamento atrasado contado');
select is((interno.saude_operacao()->>'ok')::bool, false, 'fechamento atrasado derruba ok');

-- Falha do fechar_boloes na última hora.
select pg_temp.f17_falhar_job('fechar_boloes');
select ok((interno.saude_operacao()->'cron_falhas_1h') ? 'fechar_boloes', 'falha do job aparece por nome');
select is((interno.saude_operacao()->'cron_falhas_1h'->>'fechar_boloes')::int, 1, 'uma falha contada');

-- Alerta: duas rodadas com o mesmo problema.
select lives_ok('select interno.alertar_saude_operacao()', 'primeira rodada do alerta');
select lives_ok('select interno.alertar_saude_operacao()', 'segunda rodada do alerta');
select is((select count(*)::int from public.ocorrencia
            where origem = 'sistema' and bolao_id is null and tipo = 'alerta_montado'), 1,
  'uma ocorrência só para o mesmo tipo enquanto aberta');
select is((select prioridade from public.ocorrencia where origem = 'sistema' and tipo = 'alerta_montado'), 'critica',
  'ocorrência crítica');
select is(
  (select array_agg(referencia order by referencia) from public.notificacao
    where destinatario_id = :'gava' and tipo = 'alerta_saude'),
  array['saude:cron_falhas_1h:' || to_char(now() at time zone 'America/Sao_Paulo', 'YYYY-MM-DD-HH24'),
        'saude:fechamentos_atrasados:' || to_char(now() at time zone 'America/Sao_Paulo', 'YYYY-MM-DD-HH24')],
  'equipe avisada uma vez por tipo e hora');
select is((select count(*)::int from public.notificacao where destinatario_id = :'ex_equipe'), 0,
  'papel revogado não recebe');
select is((interno.saude_operacao()->>'ocorrencias_criticas_abertas')::int, 1, 'ocorrência crítica aparece no painel');
select is(
  (select array_agg(k order by k) from public.ocorrencia o
     join public.ocorrencia_privado p on p.ocorrencia_id = o.id, jsonb_object_keys(p.dados->'saude'->'tipos') k
    where o.origem = 'sistema' and o.tipo = 'alerta_montado'),
  array['cron_falhas_1h', 'fechamentos_atrasados'],
  'ocorrência já aberta acumula os tipos novos nos dados');

-- Volta ao verde: problemas resolvidos e ocorrência encerrada.
update public.bolao set fecha_em = now() + interval '1 day' where id = :'b';
delete from cron.job_run_details where runid = -17001;
update public.ocorrencia set estado = 'encerrada' where origem = 'sistema';
select is((interno.saude_operacao()->>'ok')::bool, true, 'painel volta a ok');

-- Aviso preso em `enviando` com data-alvo de 2 h atrás.
update public.notificacao set estado = 'enviando', data_alvo = now() - interval '2 hours',
       proxima_tentativa_em = now() + interval '3 min'
 where destinatario_id = :'gava' and referencia like 'saude:fechamentos_atrasados:%';
select is((interno.saude_operacao()->>'avisos_atrasados')::int, 1, 'aviso preso em enviando conta como atrasado');
update public.notificacao set estado = 'enviada', enviada_em = now()
 where destinatario_id = :'gava' and referencia like 'saude:fechamentos_atrasados:%';
select is((interno.saude_operacao()->>'ok')::bool, true, 'aviso entregue volta a ok');

-- cron_atrasados e cron_inativos, com agendador vivo há mais de 5 min (histórico antigo).
select pg_temp.f17_agendador_vivo();

-- Deploy: job recém-agendado, sem histórico, nunca visto pelo alerta. Não é falso alarme.
select cron.schedule('f17_novo', '* * * * *', 'select 1');
select is((interno.saude_operacao()->>'ok')::bool, true, 'job recém-agendado sem histórico não acusa');
select is(interno.alertar_saude_operacao(), 0, 'primeira rodada do alerta depois do deploy não acusa nada');
select is((select count(*)::int from public.ocorrencia where estado not in ('encerrada', 'arquivada')), 0,
  'primeira rodada não abre ocorrência');
select ok(exists (select 1 from interno.cron_job_visto v join cron.job j using (jobid) where j.jobname = 'f17_novo'),
  'alerta registra quando viu o job');
update interno.cron_job_visto set visto_em = now() - interval '20 min'
 where jobid = (select jobid from cron.job where jobname = 'f17_novo');
select ok((interno.saude_operacao()->'cron_atrasados') ? 'f17_novo',
  'passada a tolerância desde que foi visto, sem execução nenhuma, acusa');

-- Execução corrente (running) recente: o job não se acusa.
select pg_temp.f17_job('f17_rodando', '* * * * *', true, null);
insert into cron.job_run_details (jobid, runid, database, username, command, status, start_time)
  select jobid, -17003, database, username, command, 'running', now() - interval '1 min'
    from cron.job where jobname = 'f17_rodando';
select ok(not (interno.saude_operacao()->'cron_atrasados') ? 'f17_rodando', 'execução em andamento não se acusa');

select pg_temp.f17_job('f17_atrasado', '* * * * *', true, interval '20 min');
select ok((interno.saude_operacao()->'cron_atrasados') ? 'f17_atrasado', 'job de minuto sem sucesso há 20 min acusa');
select is((interno.saude_operacao()->>'ok')::bool, false, 'job atrasado derruba ok');
select is((interno.saude_operacao()->'cron_atrasados'->>'f17_atrasado')::int, 20, 'minutos desde o último sucesso');
select pg_temp.f17_job('f17_desligado', '* * * * *', false, interval '20 min');
select ok((interno.saude_operacao()->'cron_atrasados') ? 'f17_desligado', 'job de minuto desativado também acusa atraso');
select ok((interno.saude_operacao()->'cron_inativos') ? 'f17_desligado', 'job desativado aparece em cron_inativos');
select pg_temp.f17_job('f17_sem_historico', '* * * * *', true, null);
select ok((interno.saude_operacao()->'cron_atrasados') ? 'f17_sem_historico',
  'job sem histórico acusa quando o agendador está vivo');
select pg_temp.f17_job('f17_cinco_atrasado', '*/5 * * * *', true, interval '12 min');
select pg_temp.f17_job('f17_cinco_em_dia', '*/5 * * * *', true, interval '8 min');
select ok((interno.saude_operacao()->'cron_atrasados') ? 'f17_cinco_atrasado', 'job de 5 min acusa depois de 10 min');
select ok(not (interno.saude_operacao()->'cron_atrasados') ? 'f17_cinco_em_dia', 'job de 5 min em dia não acusa');

-- Job agendado sem segredo no comando.
select is((select count(*)::int from cron.job
            where jobname = 'alerta_saude' and schedule = '*/5 * * * *' and active
              and command = 'select interno.alertar_saude_operacao()'
              and command !~* '(bearer|token|eyJ|http)'), 1,
  'job alerta_saude a cada 5 min, sem token');

select * from finish();
rollback;
