#!/usr/bin/env bash
# Integração do portão de lançamento (F17.11, PGX-380): somente Supabase LOCAL descartável.
# Reset antes e depois. Seed de produção com o concurso FICTÍCIO 9999; o portão abre no
# bootstrap; Passe ligado sempre fecha; AbacatePay beta ligado fecha sem -v aceite_abacatepay=sim
# e abre com ele; uma falha da fumaça fecha o portão. Mutações só dentro de transação desfeita.
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ ${COTA_F17_LOCAL:-} == 1 ]] || { echo 'Defina COTA_F17_LOCAL=1: este teste reseta o Supabase local.' >&2; exit 2; }
for c in psql supabase; do
  command -v "$c" >/dev/null || { echo "FALHA: $c indisponivel" >&2; exit 2; }
done
DB='host=127.0.0.1 port=54322 dbname=postgres user=postgres'
unset PGSERVICE PGHOST PGHOSTADDR PGPORT PGDATABASE PGUSER
raiz_sql=$PWD
if command -v cygpath >/dev/null; then raiz_sql=$(cygpath -m "$PWD"); fi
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
psql_local() { psql -X -w "$DB" -v ON_ERROR_STOP=1 "$@"; }
falha() {
  local esperado=$1; shift
  if "$@" >"$tmp/saida" 2>&1; then
    cat "$tmp/saida"; echo "FALHA: aceitou $esperado"; exit 1
  fi
  grep -F "$esperado" "$tmp/saida" >/dev/null || { cat "$tmp/saida"; exit 1; }
  if grep -q 'PORTAO ABERTO' "$tmp/saida"; then cat "$tmp/saida"; exit 1; fi
  echo "OK: rejeitou $esperado"
}
abre() {
  "$@" >"$tmp/saida" 2>&1 || { cat "$tmp/saida"; echo 'FALHA: portao nao abriu'; exit 1; }
  grep -q '^PORTAO ABERTO$' "$tmp/saida" || { cat "$tmp/saida"; echo 'FALHA: sem PORTAO ABERTO'; exit 1; }
  echo 'OK: PORTAO ABERTO'
}
# Mutação de configuração só no fixture: trigger de imutabilidade restaurado antes do portão.
caso() {
  local sql=$1; shift
  printf "begin;\nalter table public.config_loteria disable trigger user;\n%s;\nalter table public.config_loteria enable trigger user;\n%s\n\\\\ir '%s/scripts/lancamento/portao.sql'\nrollback;\n" \
    "$sql" "$*" "$raiz_sql" >"$tmp/caso.sql"
  echo "$tmp/caso.sql"
}
liga() { echo "update public.config_loteria set flags = jsonb_set(flags, '{$1}', 'true')"; }

# Sem o calendário conferido, a fumaça fecha o portão.
falha 'fumaca_concurso' psql_local -f scripts/lancamento/portao.sql
# 9999 é EXCLUSIVAMENTE fixture local, nunca uma confirmação da CAIXA.
psql_local -q -v numero_concurso=9999 -v sorteio_previsto_em=2026-12-31T20:00:00-03:00 \
  -v origem_calendario='TESTE LOCAL F17; NAO OFICIAL' -f supabase/seed_producao.sql >/dev/null
abre psql_local -f scripts/lancamento/portao.sql

falha 'passe_ligado ligado' psql_local -f "$(caso "$(liga passe_ligado)")"
falha 'passe_ligado ligado' psql_local -f "$(caso "$(liga passe_ligado)" '\set aceite_abacatepay sim')"
falha 'abacatepay_beta ligado sem aceite registrado' psql_local -f "$(caso "$(liga abacatepay_beta)")"
falha 'abacatepay_beta ligado sem aceite registrado' psql_local -f "$(caso "$(liga abacatepay_beta)" '\set aceite_abacatepay talvez')"
abre psql_local -f "$(caso "$(liga abacatepay_beta)" '\set aceite_abacatepay sim')"
# Aceite não abre um portão que a fumaça fecha por outro motivo.
falha 'fumaca_concurso' psql_local -f "$(caso "$(liga abacatepay_beta)" "update public.concurso set numero = 0; \\set aceite_abacatepay sim")"
# A fumaça sozinha continua exigindo as duas flags desligadas (sem o aceite do portão).
printf "begin;\nalter table public.config_loteria disable trigger user;\n%s;\nalter table public.config_loteria enable trigger user;\n\\\\ir '%s/scripts/lancamento/fumaca.sql'\nrollback;\n" \
  "$(liga abacatepay_beta)" "$raiz_sql" >"$tmp/fumaca.sql"
if psql_local -f "$tmp/fumaca.sql" >"$tmp/saida" 2>&1; then cat "$tmp/saida"; echo 'FALHA: fumaca aceitou beta ligado'; exit 1; fi
grep -q 'fumaca_flags' "$tmp/saida" || { cat "$tmp/saida"; exit 1; }
echo 'OK: fumaca sozinha rejeita beta ligado'
# O aceite só vale vindo do portão (-v): uma configuração do ambiente (PGOPTIONS, ALTER ROLE) não conta.
if PGOPTIONS='-c cota.aceite_abacatepay=sim' psql_local -f "$tmp/fumaca.sql" >"$tmp/saida" 2>&1; then
  cat "$tmp/saida"; echo 'FALHA: fumaca aceitou aceite do ambiente'; exit 1
fi
grep -q 'fumaca_flags' "$tmp/saida" || { cat "$tmp/saida"; exit 1; }
echo 'OK: fumaca ignora aceite do ambiente'
echo 'PORTAO INTEGRACAO OK'
