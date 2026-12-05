#!/usr/bin/env bash
# Integração real: somente Supabase LOCAL descartável. Reset antes e depois.
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ ${COTA_F17_LOCAL:-} == 1 ]] || { echo 'Defina COTA_F17_LOCAL=1: este teste reseta o Supabase local.' >&2; exit 2; }
command -v psql >/dev/null || { echo 'FALHA: psql indisponivel' >&2; exit 2; }
command -v supabase >/dev/null || { echo 'FALHA: supabase indisponivel' >&2; exit 2; }
DB='host=127.0.0.1 port=54322 dbname=postgres user=postgres'
raiz_sql=$PWD
# Caminhos dentro de \ir não passam pela conversão de argumentos do Git Bash.
if command -v cygpath >/dev/null; then raiz_sql=$(cygpath -m "$PWD"); fi
# Autenticação via pgpass/PGPASSFILE fora do repositório; nunca imprima credenciais.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
supabase db reset --yes
limpar() {
  local resultado=$?
  trap - EXIT
  if ! supabase db reset --yes; then
    echo 'FALHA: reset final; remova o calendario ficticio antes de reutilizar o banco' >&2
    resultado=1
  fi
  rm -rf "$tmp"
  exit "$resultado"
}
trap limpar EXIT
psql_local() { psql -X "$DB" -v ON_ERROR_STOP=1 "$@"; }
falha() {
  local esperado=$1; shift
  if "$@" >"$tmp/saida" 2>&1; then
    echo "FALHA: aceitou $esperado"; exit 1
  fi
  grep -F "$esperado" "$tmp/saida" >/dev/null || { cat "$tmp/saida"; exit 1; }
  if grep -q 'FUMACA OK' "$tmp/saida"; then cat "$tmp/saida"; exit 1; fi
  echo "OK: rejeitou $esperado"
}
falha 'fumaca_concurso' psql_local -f scripts/lancamento/fumaca.sql
falha 'seed_calendario_pendente' psql_local -f supabase/seed_producao.sql
# 9999 é EXCLUSIVAMENTE fixture local, nunca uma confirmação da CAIXA.
seed() {
  psql_local -v numero_concurso=9999 -v sorteio_previsto_em=2026-12-31T20:00:00-03:00 \
    -v origem_calendario='TESTE LOCAL F17; NAO OFICIAL' -f supabase/seed_producao.sql
}
# A fumaça falha depois do UPDATE; o concurso deve continuar 0 em outra conexão.
psql_local -c "select cron.alter_job(jobid, active := false) from cron.job where jobname = 'fechar_boloes'"
falha fumaca_jobs seed
[[ $(psql_local -Atc "select numero from public.concurso where nome = 'Mega da Virada 2026'") == 0 ]]
psql_local -c "select cron.alter_job(jobid, active := true) from cron.job where jobname = 'fechar_boloes'"
seed
seed # reaplicação idêntica não duplica nem altera configuração publicada
falha seed_concurso_ja_configurado psql_local -v numero_concurso=9998 \
  -v sorteio_previsto_em=2026-12-31T20:00:00-03:00 \
  -v origem_calendario='TESTE LOCAL F17; NAO OFICIAL' -f supabase/seed_producao.sql
psql_local -f scripts/lancamento/fumaca.sql | tee "$tmp/saida"
grep -q '^FUMACA OK$' "$tmp/saida"

mutacao() {
  local esperado=$1 sql=$2
  # Cada falha fecha a conexão e desfaz a transação; nunca persiste a mutação.
  printf "begin;\n%s\n\\\\ir '%s/scripts/lancamento/fumaca.sql'\nrollback;\n" "$sql" "$raiz_sql" >"$tmp/caso.sql"
  falha "$esperado" psql_local -f "$tmp/caso.sql"
}
mutacao fumaca_concurso "update public.concurso set numero = 0;"
mutacao fumaca_concurso "update public.concurso set sorteio_previsto_em = '2027-01-01 00:00:00-03';"
mutacao fumaca_prazos "update public.concurso set encerra_apostas_em = '2026-12-31 16:00:00-03';"
mutacao fumaca_rls 'alter table public.concurso disable row level security;'
mutacao fumaca_rls 'create table public.f17_sem_rls (id int) partition by range(id);'
mutacao fumaca_interno 'grant execute on function interno.recurso_ligado(uuid,text) to anon;'
mutacao fumaca_interno 'grant execute on function interno.recurso_ligado(uuid,text) to public;'
mutacao fumaca_jobs "select cron.alter_job(jobid, active := false) from cron.job where jobname = 'fechar_boloes';"
mutacao fumaca_jobs "select cron.unschedule('selar_no_limite');"
mutacao fumaca_jobs "select cron.unschedule('alerta_saude');"
# Alterações inválidas só no fixture, com trigger restaurado antes da fumaça.
config_mutacao() {
  mutacao "$1" "alter table public.config_loteria disable trigger user; $2; alter table public.config_loteria enable trigger user;"
}
config_mutacao fumaca_flags "update public.config_loteria set flags = jsonb_set(flags, '{passe_ligado}', 'true')"
config_mutacao fumaca_flags "update public.config_loteria set flags = jsonb_set(flags, '{abacatepay_beta}', 'true')"
config_mutacao fumaca_prazos "update public.config_loteria set politicas_prazo = politicas_prazo - 'encerrar_sem_recebi_dias'"
config_mutacao fumaca_prazos "update public.config_loteria set politicas_prazo = jsonb_set(politicas_prazo, '{prazo_repasse_dias}', '6')"
config_mutacao fumaca_limites "update public.config_loteria set limites_canal = jsonb_set(limites_canal, '{amigos,total_cotas_max}', '50')"
config_mutacao fumaca_limites "update public.config_loteria set limites_canal = jsonb_set(limites_canal, '{amigos,participantes_max}', '100')"
psql_local -f scripts/lancamento/fumaca.sql
supabase db reset --yes
trap 'rm -rf "$tmp"' EXIT
echo 'TESTES F17 OK'
