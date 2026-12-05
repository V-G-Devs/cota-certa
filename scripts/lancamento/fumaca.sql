\set ON_ERROR_STOP on
-- Somente leitura; também pode ser incluído dentro da transação do seed.
-- Execute como operador de migração, com acesso aos catálogos e ao pg_cron.
do $fumaca$
declare
  cfg public.config_loteria;
  concurso public.concurso;
  chave text;
  esperado text;
  problema text;
begin
  if (select count(*) from public.config_loteria) <> 1 then
    raise exception 'fumaca_config: esperado bootstrap com uma configuracao';
  end if;
  cfg := interno.config_atual('megasena');
  if cfg.id is null or cfg.versao <> 1 then
    raise exception 'fumaca_config: configuracao inicial indisponivel';
  end if;
  foreach chave in array array['abacatepay_beta', 'passe_ligado'] loop
    -- Só o portão (F17.11) repassa o aceite escrito do AbacatePay; o Passe nunca tem exceção.
    continue when chave = 'abacatepay_beta'
      and current_setting('cota.aceite_abacatepay', true) is not distinct from 'sim';
    if interno.recurso_ligado(null, chave) is distinct from false
       or (cfg.flags -> chave) is distinct from 'false'::jsonb then
      raise exception 'fumaca_flags: % deve estar explicitamente desligada', chave;
    end if;
  end loop;
  if (select count(*) from public.concurso
      where modalidade = 'megasena' and nome = 'Mega da Virada 2026') <> 1 then
    raise exception 'fumaca_concurso: esperado um concurso da Virada 2026';
  end if;
  select * into concurso from public.concurso
    where modalidade = 'megasena' and nome = 'Mega da Virada 2026';
  if concurso.numero <= 0 or concurso.config_id is distinct from cfg.id
     or concurso.fuso is distinct from 'America/Sao_Paulo'
     or (concurso.sorteio_previsto_em at time zone 'America/Sao_Paulo')::date
        is distinct from date '2026-12-31' then
    raise exception 'fumaca_concurso: numero positivo e sorteio em 31/12/2026 obrigatorios';
  end if;
  for chave, esperado in select * from (values
    ('fechamento_padrao', '2026-12-30 18:00:00-03'),
    ('fechamento_maximo', '2026-12-30 20:00:00-03'),
    ('abertura_lotericas', '2026-12-31 08:00:00-03'),
    ('aviso_registro_desde', '2026-12-31 12:00:00-03'),
    ('alerta_equipe_registro', '2026-12-31 15:00:00-03'),
    ('limite_registro', '2026-12-31 17:00:00-03')
  ) as prazos(chave, esperado) loop
    if (cfg.politicas_prazo ->> chave)::timestamptz is distinct from esperado::timestamptz
       or not (esperado::timestamptz < concurso.sorteio_previsto_em) then
      raise exception 'fumaca_prazos: % invalido ou posterior ao sorteio', chave;
    end if;
  end loop;
  if concurso.encerra_apostas_em is distinct from
       (cfg.politicas_prazo ->> 'limite_registro')::timestamptz
     or (cfg.politicas_prazo ->> 'conciliacao_duracao')::interval is distinct from interval '2 hours'
     or (cfg.politicas_prazo ->> 'selo_apos_fechamento')::interval is distinct from interval '4 hours'
     or (cfg.politicas_prazo -> 'encerrar_sem_recebi_dias') is distinct from '15'::jsonb
     or (cfg.politicas_prazo -> 'prazo_repasse_dias') is distinct from '5'::jsonb then
    raise exception 'fumaca_prazos: duracoes, dias ou encerramento invalidos';
  end if;
  for chave, esperado in select * from (values
    ('total_cotas_max', '100'), ('participantes_max', '50'),
    ('cota_min_ct', '100'), ('dezenas_max', '15')
  ) as limites(chave, esperado) loop
    if (cfg.limites_canal -> 'amigos' -> chave) is distinct from esperado::jsonb then
      raise exception 'fumaca_limites: % deve ser %', chave, esperado;
    end if;
  end loop;
  select string_agg(c.relname, ', ' order by c.relname) into problema
    from pg_catalog.pg_class c
    where c.relnamespace = 'public'::regnamespace
      and c.relkind in ('r', 'p') and not c.relrowsecurity;
  if problema is not null then
    raise exception 'fumaca_rls: tabelas sem RLS: %', problema;
  end if;
  -- Privilégio efetivo: inclui grants herdados e o grant implícito a PUBLIC.
  -- Mais estrito que apenas SECURITY DEFINER: nenhum helper interno exposto.
  select string_agg(p.oid::regprocedure::text, ', ' order by p.oid) into problema
    from pg_catalog.pg_proc p
    where p.pronamespace = 'interno'::regnamespace
      and (has_function_privilege('anon', p.oid, 'EXECUTE')
        or has_function_privilege('authenticated', p.oid, 'EXECUTE'));
  if problema is not null then
    raise exception 'fumaca_interno: EXECUTE para cliente: %', problema;
  end if;
  if to_regclass('cron.job') is null then
    raise exception 'fumaca_jobs: cron.job ausente';
  end if;
  -- Inventário das migrações presentes; F16 ainda não tem jobs nesta base (F17.7: alerta_saude).
  select string_agg(e.nome, ', ' order by e.nome) into problema
    from (values
      ('processar_pedidos_privacidade', '*/15 * * * *'),
      ('expirar_rascunhos', '0 6 * * *'), ('limpar_limites', '0 7 * * *'),
      ('processar_fila', '* * * * *'), ('expirar-reservas', '* * * * *'),
      ('fechar_boloes', '* * * * *'), ('repedir_montagens', '* * * * *'),
      ('finalizar_conciliacoes', '* * * * *'), ('selar_no_limite', '* * * * *'),
      ('alertar_registro', '* * * * *'), ('carimbar_historico', '* * * * *'),
      ('avisar_fotos_faltantes', '* * * * *'), ('limpar_orfaos', '17 * * * *'),
      ('resultado_buscar', '* * * * *'), ('resultado_processar', '* * * * *'),
      ('premios_rotina', '0 13 * * *'), ('rateio_estimar', '*/2 * * * *'),
      ('entregar-avisos', '* * * * *'), ('lembretes', '*/5 * * * *'),
      ('alerta_saude', '*/5 * * * *')
    ) as e(nome, frequencia)
    where not exists (select 1 from cron.job j
      where j.jobname = e.nome and j.active and j.schedule = e.frequencia
        and j.database = current_database());
  if problema is not null then
    raise exception 'fumaca_jobs: ausentes, inativos ou agenda divergente: %', problema;
  end if;
  if to_regclass('public.plano') is not null then
    raise exception 'fumaca_plano: integrar contrato da F16 antes de liberar o bootstrap';
  end if;
end
$fumaca$;
\echo FUMACA OK
