\set ON_ERROR_STOP on
-- Somente leitura; também pode ser incluído dentro da transação do seed.
-- Execute como operador de migração, com acesso aos catálogos e ao pg_cron.
-- -v contexto=lancamento|restauracao (PGX-400): lancamento (padrão, deploy e portão) roda as duas
-- partes; restauracao (restaurar_local.sh) roda só a estrutural (RLS, EXECUTE de interno, jobs), porque
-- um dump correto pode ter configuração v2+, flag ligado e dados que não vieram do seed de produção.
\if :{?contexto}
\else
  \set contexto lancamento
\endif
select set_config('cota.fumaca_contexto', :'contexto', false) as _contexto,
       :'contexto' = 'lancamento' as fumaca_bootstrap \gset
do $contexto$
begin
  if current_setting('cota.fumaca_contexto') not in ('lancamento', 'restauracao') then
    raise exception 'fumaca_contexto: use lancamento ou restauracao, recebido %',
      current_setting('cota.fumaca_contexto');
  end if;
end
$contexto$;
-- -v teto_participantes=50|100: teto aprovado na F17.8 (L-53); padrão 50, o da largada.
\if :{?teto_participantes}
\else
  \set teto_participantes 50
\endif
select set_config('cota.teto_participantes', :'teto_participantes', false) as _teto \gset
-- Aceite escrito do AbacatePay só por -v aceite_abacatepay=sim (o portão repassa). Sempre regravado
-- aqui: uma configuração do ambiente (PGOPTIONS, ALTER ROLE/DATABASE SET) não vale como aceite.
\if :{?aceite_abacatepay}
\else
  \set aceite_abacatepay nao
\endif
select set_config('cota.aceite_abacatepay', :'aceite_abacatepay', false) as _aceite \gset
-- Parte de bootstrap: configuração, flags, concurso, prazos e limites do seed de produção.
\if :fumaca_bootstrap
do $bootstrap$
declare
  cfg public.config_loteria;
  concurso public.concurso;
  chave text;
  esperado text;
  problema text;
begin
  cfg := interno.config_atual('megasena');
  if cfg.id is null then
    raise exception 'fumaca_config: configuracao vigente indisponivel';
  end if;
  -- O portão confere o que vai valer: nenhuma versão publicada depois da vigente (agendada).
  select string_agg('v' || c.versao, ', ' order by c.versao) into problema
    from public.config_loteria c
   where c.modalidade = 'megasena' and c.estado = 'publicada' and c.versao > cfg.versao;
  if problema is not null then
    raise exception 'fumaca_config: versao agendada ainda nao vigente: %', problema;
  end if;
  -- Histórico: v1 é o bootstrap do seed; v2..vN vêm de propostas publicadas pela F15, sem lacunas.
  select string_agg('v' || c.versao, ', ' order by c.versao) into problema
    from (select c.*, row_number() over (order by c.versao) as ordem
            from public.config_loteria c where c.modalidade = 'megasena') c
    left join public.config_proposta p on p.id = c.origem_proposta_id
   where c.versao <> c.ordem or c.estado <> 'publicada'
      or (c.versao = 1) is distinct from (c.origem_proposta_id is null)
      or (c.origem_proposta_id is not null and p.estado is distinct from 'publicada');
  if problema is not null or exists (select 1 from public.config_loteria c where c.modalidade <> 'megasena') then
    raise exception 'fumaca_historico: versoes fora do contrato (bootstrap v1 e propostas publicadas): %',
      coalesce(problema, 'modalidade inesperada');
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
  if concurso.numero <= 0
     or not exists (select 1 from public.config_loteria c where c.id = concurso.config_id
                     and c.modalidade = 'megasena' and c.estado = 'publicada' and c.versao <= cfg.versao)
     or concurso.fuso is distinct from 'America/Sao_Paulo'
     or (concurso.sorteio_previsto_em at time zone 'America/Sao_Paulo')::date
        is distinct from date '2027-01-01' then
    raise exception 'fumaca_concurso: numero positivo e sorteio em 01/01/2027 obrigatorios (D-18)';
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
  if current_setting('cota.teto_participantes') not in ('50', '100') then
    raise exception 'fumaca_limites: teto_participantes deve ser 50 ou 100 (L-53), recebido %',
      current_setting('cota.teto_participantes');
  end if;
  for chave, esperado in select * from (values
    ('total_cotas_max', '100'), ('participantes_max', current_setting('cota.teto_participantes')),
    ('cota_min_ct', '100'), ('dezenas_max', '15')
  ) as limites(chave, esperado) loop
    if (cfg.limites_canal -> 'amigos' -> chave) is distinct from esperado::jsonb then
      raise exception 'fumaca_limites: % deve ser %', chave, esperado;
    end if;
  end loop;
  -- F16.1: o modelo do Passe existe, mas desligado (D-08): nenhuma compra pode existir.
  if to_regclass('public.compra') is null then
    raise exception 'fumaca_plano: modelo do Passe ausente (F16.1)';
  end if;
  if exists (select 1 from public.compra) then
    raise exception 'fumaca_plano: compra registrada com o Passe desligado (D-08)';
  end if;
end
$bootstrap$;
\endif

-- Parte estrutural: vale para lançamento e restauração.
do $estrutura$
declare
  problema text;
begin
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
  -- Inventário das migrações presentes (F17.7: alerta_saude; F16.9: reconciliar_cobrancas).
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
      ('alerta_saude', '*/5 * * * *'), ('reconciliar_cobrancas', '*/2 * * * *')
    ) as e(nome, frequencia)
    where not exists (select 1 from cron.job j
      where j.jobname = e.nome and j.active and j.schedule = e.frequencia
        and j.database = current_database());
  if problema is not null then
    raise exception 'fumaca_jobs: ausentes, inativos ou agenda divergente: %', problema;
  end if;
end
$estrutura$;
\if :fumaca_bootstrap
\echo FUMACA OK
\else
\echo FUMACA ESTRUTURAL OK
\endif
