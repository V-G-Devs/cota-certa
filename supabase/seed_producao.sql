\set ON_ERROR_STOP on
-- PENDENTE_CAIXA_F17_11: não há número nem horário oficial confirmados neste arquivo.
-- Parâmetros psql obrigatórios; 0 é marcador que SEMPRE falha. Consulte o runbook.
\if :{?numero_concurso}
\else
  \set numero_concurso 0
\endif
\if :{?sorteio_previsto_em}
\else
  \set sorteio_previsto_em PENDENTE_CAIXA_F17_11
\endif
\if :{?origem_calendario}
\else
  \set origem_calendario PENDENTE_CAIXA_F17_11
\endif

begin;
-- Nunca desliga triggers nem reescreve a configuração publicada pela 0206.
-- Impede publicação/criação de bolões durante o bootstrap.
lock table public.bolao, public.concurso, public.config_loteria in share row exclusive mode;
select set_config('lancamento.numero', :'numero_concurso', true) as numero_validar,
       set_config('lancamento.sorteio', :'sorteio_previsto_em', true) as sorteio_validar,
       set_config('lancamento.origem', :'origem_calendario', true) as origem_validar \gset
do $seed$
declare
  v_numero integer := current_setting('lancamento.numero')::integer;
  sorteio timestamptz;
  origem text := current_setting('lancamento.origem');
  alvo public.concurso;
begin
  if v_numero <= 0 or current_setting('lancamento.sorteio') = 'PENDENTE_CAIXA_F17_11'
     or origem = 'PENDENTE_CAIXA_F17_11' or btrim(origem) = '' then
    raise exception 'seed_calendario_pendente: confirmar numero, horario e fonte na F17.11';
  end if;
  sorteio := current_setting('lancamento.sorteio')::timestamptz;
  if current_setting('lancamento.sorteio') !~ '(Z|[+-][0-9]{2}:[0-9]{2})$'
     or (sorteio at time zone 'America/Sao_Paulo')::date <> date '2027-01-01' then
    raise exception 'seed_calendario_invalido: use 01/01/2027 (concurso 3100, D-18) com fuso explicito';
  end if;
  select * into strict alvo from public.concurso
    where modalidade = 'megasena' and nome = 'Mega da Virada 2026';
  if exists (select 1 from public.bolao where concurso_id = alvo.id)
     or alvo.status <> 'aberto' or alvo.sorteio_real_em is not null then
    raise exception 'seed_bootstrap_encerrado: concurso ja em uso; preparar migracao revisada';
  end if;
  if alvo.numero <> 0 and (alvo.numero <> v_numero
     or alvo.sorteio_previsto_em <> sorteio or alvo.origem_calendario <> origem) then
    raise exception 'seed_concurso_ja_configurado: nao sobrescrever calendario existente';
  end if;
  update public.concurso set numero = v_numero,
    sorteio_previsto_em = sorteio, origem_calendario = origem
    where id = alvo.id and public.concurso.numero = 0;
end
$seed$;
-- A própria fumaça valida configuração inicial, Passe desligado, RLS e jobs.
-- Qualquer falha aborta a transação, inclusive a atualização do concurso.
\ir ../scripts/lancamento/fumaca.sql
commit;
\echo SEED PRODUCAO OK
