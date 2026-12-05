-- F17.7 (PGX-370): painel de saúde da operação e alerta a cada 5 min.
-- interno.saude_operacao() devolve um jsonb com o que está atrasado ou falhando; `ok` só é true com tudo
-- zerado. Lê só (cron.job, cron.job_run_details, bolao, fechamento, notificacao, ocorrencia).
-- Nomes de jobs vêm de cron.job; o único filtro fixo é "roda a cada minuto" (schedule '* * * * *').
-- interno.alertar_saude_operacao() roda no job `alerta_saude`: para cada tipo com problema abre ocorrência
-- crítica de sistema (sem bolão) e avisa a equipe vigente, uma vez por tipo e hora.
--
-- Desvios e regras documentados:
-- * `entrada_webhook` (F16.6) ainda não existe: webhooks_erro e webhooks_quarentena contam 0 enquanto
--   to_regclass('public.entrada_webhook') for null. Quando a tabela vier, a contagem por estado 'erro' e
--   'quarentena' vale sem nova migração (SQL dinâmico); se a coluna `estado` faltar ou a consulta falhar,
--   o painel não quebra e acusa webhooks_contrato_divergente = 1. A F16.6 deve trocar por consulta estática.
-- * Frequência (o único filtro fixo; nomes vêm de cron.job): '* * * * *' tolera 5 min sem sucesso;
--   '*/N * * * *' tolera max(5, 2N) min (alerta_saude, de 5 em 5, tolera 10 min: o vigia também é vigiado).
--   Job ativo ou não entra na conta; job desativado aparece ainda em cron_inativos (todo job inativo do banco).
-- * Carência por job: a tolerância só começa a contar a partir do maior entre (a) a evidência de agendador
--   vivo, que é a execução mais antiga em cron.job_run_details deste banco ou, sem histórico nenhum, o início
--   do servidor + 5 min (pg_postmaster_start_time), e (b) quando o job foi visto pela primeira vez em
--   interno.cron_job_visto (gravada pela migração e por cada rodada do alerta; job nunca visto conta como
--   visto agora). Assim job recém-agendado num banco com histórico antigo (deploy, ensaio) não dá falso
--   alarme, inclusive o próprio alerta_saude na 1ª execução; e job sem histórico nenhum acusa depois da
--   tolerância, como pg_cron que não sobe depois de um restart ou de um deploy.
-- * Execução em andamento (starting/running/sending/connecting) iniciada dentro da tolerância conta como
--   viva: o job que está rodando não se acusa. Execução presa há mais que a tolerância acusa.
-- * abrir_ocorrencia_sistema deduplica por (bolao_id, tipo) e sem bolão só cabem 'alerta_montado',
--   'financeira' e 'webhook_quarentena': campos do painel que caem no mesmo tipo dividem a ocorrência aberta;
--   cada rodada acumula em ocorrencia_privado.dados->'saude'->'tipos' o campo, a quantidade e o horário, e
--   guarda o retrato mais recente em dados->'saude'->'resumo'.
-- * ocorrencias_criticas_abertas entra no `ok`, mas não gera alerta próprio: é consequência do próprio
--   alerta e geraria laço; a ocorrência já está na fila da equipe.
-- * avisos_atrasados: notificação de modelo com push (envia_push) em 'pendente' ou 'enviando' com data-alvo
--   e próxima tentativa vencidas há mais de 10 min, ou data-alvo vencida há mais de 1 h. Por desenho, o
--   critério de 1 h também acusa aviso com push ainda em retentativa longa (backoff 1/5/15/60 min da F14):
--   aviso que não sai em 1 h já é problema para a equipe olhar.

-- Quando o painel viu cada job pela primeira vez (carência de job recém-agendado). Só o dono escreve.
create table interno.cron_job_visto (
  jobid bigint primary key,
  visto_em timestamptz not null default now()
);
alter table interno.cron_job_visto enable row level security;
revoke all on interno.cron_job_visto from public, anon, authenticated, service_role, cota_equipe;

create function interno.saude_operacao()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_agora timestamptz := pg_catalog.now();
  v_falhas jsonb;
  v_atrasados jsonb;
  v_inativos jsonb;
  v_vivo_desde timestamptz;
  v_fechamentos int;
  v_conciliacoes int;
  v_selos int;
  v_montados int;
  v_webhooks_erro int := 0;
  v_webhooks_quarentena int := 0;
  v_webhooks_divergente int := 0;
  v_avisos int;
  v_criticas int;
  v_tabela regclass;
begin
  -- Login da equipe só com papel vigente (mesmo critério de abrir_ocorrencia_sistema).
  if pg_catalog.pg_has_role(session_user, 'cota_equipe', 'USAGE') and not interno.eh_equipe() then
    perform interno.falhar('sem_permissao', 'equipe');
  end if;

  select coalesce(pg_catalog.jsonb_object_agg(x.jobname, x.n), '{}'::jsonb) into v_falhas
    from (select coalesce(j.jobname, 'job_' || d.jobid::text) as jobname, pg_catalog.count(*) as n
            from cron.job_run_details d
            left join cron.job j on j.jobid = d.jobid
           where d.status = 'failed'
             and d.start_time >= v_agora - interval '1 hour'
             and d.database = pg_catalog.current_database()
           group by 1) x;

  -- Desde quando o agendador deveria estar rodando (ver cabeçalho).
  select coalesce(pg_catalog.min(d.start_time), pg_catalog.pg_postmaster_start_time() + interval '5 min')
    into v_vivo_desde
    from cron.job_run_details d
   where d.database = pg_catalog.current_database();

  -- Valor: minutos desde o último sucesso (null se nunca teve sucesso no histórico).
  select coalesce(pg_catalog.jsonb_object_agg(x.jobname, x.minutos), '{}'::jsonb) into v_atrasados
    from (select j.jobname,
                 (select (extract(epoch from v_agora - pg_catalog.max(d.end_time)) / 60)::int
                    from cron.job_run_details d
                   where d.jobid = j.jobid and d.status = 'succeeded') as minutos
            from (select c.jobid, c.jobname,
                         case when pg_catalog.btrim(c.schedule) = '* * * * *' then interval '5 min'
                              when pg_catalog.btrim(c.schedule) ~ '^\*/[0-9]{1,2} \* \* \* \*$' then
                                greatest(interval '5 min', pg_catalog.make_interval(mins =>
                                  2 * pg_catalog.substring(pg_catalog.btrim(c.schedule), '^\*/([0-9]{1,2})')::int))
                         end as tolerancia
                    from cron.job c
                   where c.database = pg_catalog.current_database()) j
           where j.tolerancia is not null
             and greatest(v_vivo_desde,
                          coalesce((select v.visto_em from interno.cron_job_visto v where v.jobid = j.jobid), v_agora))
                   < v_agora - j.tolerancia
             and not exists (select 1 from cron.job_run_details d
                              where d.jobid = j.jobid
                                and ((d.status = 'succeeded' and d.end_time >= v_agora - j.tolerancia)
                                  or (d.status in ('starting', 'running', 'sending', 'connecting')
                                      and d.start_time >= v_agora - j.tolerancia)))) x;

  select coalesce(pg_catalog.jsonb_object_agg(c.jobname, c.schedule), '{}'::jsonb) into v_inativos
    from cron.job c
   where not c.active and c.database = pg_catalog.current_database();

  select pg_catalog.count(*) into v_fechamentos
    from public.bolao b
   where b.estado = 'aberto' and b.fecha_em < v_agora - interval '5 min';

  select pg_catalog.count(*) into v_conciliacoes
    from public.bolao b
   where b.estado = 'fechado' and b.conciliacao_ate < v_agora - interval '5 min'
     and not exists (select 1 from public.fechamento f
                      where f.bolao_id = b.id and f.finalizado_em is not null);

  select pg_catalog.count(*) into v_selos
    from public.bolao b
   where b.estado = 'fechado' and b.selo_limite_em < v_agora - interval '5 min';

  -- Ainda `montado` (sem registro) depois das 12:00 do dia do sorteio, no fuso do concurso.
  select pg_catalog.count(*) into v_montados
    from public.bolao b
    join public.concurso c on c.id = b.concurso_id
   where b.estado = 'montado'
     and c.sorteio_previsto_em is not null
     and v_agora >= (((c.sorteio_previsto_em at time zone c.fuso)::date + time '12:00') at time zone c.fuso);

  v_tabela := pg_catalog.to_regclass('public.entrada_webhook');
  if v_tabela is not null then
    if exists (select 1 from pg_catalog.pg_attribute a
                where a.attrelid = v_tabela and a.attname = 'estado' and a.attnum > 0 and not a.attisdropped) then
      begin
        execute pg_catalog.format(
          'select pg_catalog.count(*) filter (where estado::text = ''erro''), '
          || 'pg_catalog.count(*) filter (where estado::text = ''quarentena'') from %s', v_tabela)
          into v_webhooks_erro, v_webhooks_quarentena;
      exception when others then
        raise warning 'saude_operacao: contrato de entrada_webhook divergente (%: %)', sqlstate, sqlerrm;
        v_webhooks_erro := 0;
        v_webhooks_quarentena := 0;
        v_webhooks_divergente := 1;
      end;
    else
      raise warning 'saude_operacao: entrada_webhook sem a coluna estado';
      v_webhooks_divergente := 1;
    end if;
  end if;

  select pg_catalog.count(*) into v_avisos
    from public.notificacao n
    join public.modelo_aviso m on m.tipo = n.tipo and m.envia_push
   where n.estado in ('pendente', 'enviando')
     and ((n.data_alvo < v_agora - interval '10 min' and n.proxima_tentativa_em < v_agora - interval '10 min')
          or n.data_alvo < v_agora - interval '1 hour');

  select pg_catalog.count(*) into v_criticas
    from public.ocorrencia o
   where o.prioridade = 'critica' and o.estado not in ('encerrada', 'arquivada');

  return pg_catalog.jsonb_build_object(
    'cron_falhas_1h', v_falhas,
    'cron_atrasados', v_atrasados,
    'cron_inativos', v_inativos,
    'fechamentos_atrasados', v_fechamentos,
    'conciliacoes_atrasadas', v_conciliacoes,
    'selos_atrasados', v_selos,
    'montados_31_12', v_montados,
    'webhooks_erro', v_webhooks_erro,
    'webhooks_quarentena', v_webhooks_quarentena,
    'webhooks_contrato_divergente', v_webhooks_divergente,
    'avisos_atrasados', v_avisos,
    'ocorrencias_criticas_abertas', v_criticas,
    'ok', v_falhas = '{}'::jsonb and v_atrasados = '{}'::jsonb and v_inativos = '{}'::jsonb
          and v_fechamentos + v_conciliacoes + v_selos + v_montados + v_webhooks_erro + v_webhooks_quarentena
            + v_webhooks_divergente + v_avisos + v_criticas = 0);
end;
$$;

revoke execute on function interno.saude_operacao() from public, anon, authenticated;
grant execute on function interno.saude_operacao() to cota_equipe, service_role;

-- Modelo do aviso para a equipe (notificação do navegador da F14).
insert into public.modelo_aviso (tipo, titulo, corpo, link)
values ('alerta_saude', 'Alerta de saúde da operação',
        'Problema em {tipo} ({quantidade}). Rode o painel de saúde e confira a fila de ocorrências.', '/avisos')
on conflict (tipo) do nothing;

-- Job a cada 5 min. Devolve quantos tipos estavam com problema.
create function interno.alertar_saude_operacao()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_saude jsonb;
  v_hora text := pg_catalog.to_char(pg_catalog.now() at time zone 'America/Sao_Paulo', 'YYYY-MM-DD-HH24');
  v_tipo text;
  v_valor jsonb;
  v_quantidade int;
  v_perfil uuid;
  v_ocorrencia uuid;
  v_n int := 0;
begin
  -- Registra jobs novos antes de avaliar (carência a partir de agora) e esquece os removidos.
  insert into interno.cron_job_visto (jobid)
  select j.jobid from cron.job j where j.database = pg_catalog.current_database()
  on conflict (jobid) do nothing;
  delete from interno.cron_job_visto v where not exists (select 1 from cron.job j where j.jobid = v.jobid);
  v_saude := interno.saude_operacao();
  if (v_saude ->> 'ok')::boolean then
    return 0;
  end if;
  for v_tipo, v_valor in
    select e.key, e.value from pg_catalog.jsonb_each(v_saude) e
     where e.key not in ('ok', 'ocorrencias_criticas_abertas')
     order by e.key
  loop
    v_quantidade := case pg_catalog.jsonb_typeof(v_valor)
                      when 'object' then (select pg_catalog.count(*)::int from pg_catalog.jsonb_object_keys(v_valor))
                      else (v_valor #>> '{}')::int end;
    continue when v_quantidade = 0;
    v_n := v_n + 1;
    v_ocorrencia := interno.abrir_ocorrencia_sistema(null,
      case when v_tipo = 'webhooks_quarentena' then 'webhook_quarentena'
           when v_tipo in ('conciliacoes_atrasadas', 'webhooks_erro', 'webhooks_contrato_divergente') then 'financeira'
           else 'alerta_montado' end,
      'critica',
      pg_catalog.jsonb_build_object('origem', 'saude_operacao'));
    -- Ocorrência nova ou já aberta: acumula o campo e guarda o retrato mais recente.
    update public.ocorrencia_privado p
       set dados = p.dados || pg_catalog.jsonb_build_object('saude', pg_catalog.jsonb_build_object(
             'tipos', coalesce(p.dados -> 'saude' -> 'tipos', '{}'::jsonb)
                      || pg_catalog.jsonb_build_object(v_tipo, pg_catalog.jsonb_build_object(
                           'quantidade', v_quantidade, 'visto_em', pg_catalog.now())),
             'resumo', v_saude))
     where p.ocorrencia_id = v_ocorrencia;
    for v_perfil in
      select distinct e.perfil_id from public.equipe_papel e
       where e.ativo and e.revogado_em is null
       order by e.perfil_id
    loop
      perform interno.enfileirar_aviso(v_perfil, 'alerta_saude', null, 'saude:' || v_tipo || ':' || v_hora,
        pg_catalog.jsonb_build_object('tipo', v_tipo, 'quantidade', v_quantidade::text));
    end loop;
  end loop;
  return v_n;
end;
$$;

revoke execute on function interno.alertar_saude_operacao() from public, anon, authenticated, service_role, cota_equipe;

-- Agendado como os demais jobs: só a chamada interna, sem token nem URL em cron.job.
select cron.schedule('alerta_saude', '*/5 * * * *', 'select interno.alertar_saude_operacao()');

-- Todos os jobs existentes ficam vistos na implantação: a carência começa no deploy.
insert into interno.cron_job_visto (jobid)
select j.jobid from cron.job j where j.database = pg_catalog.current_database()
on conflict (jobid) do nothing;
