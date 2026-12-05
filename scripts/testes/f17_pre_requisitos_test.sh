#!/usr/bin/env bash
# Regressao: CLI ausente deve falhar com diagnostico antes de tocar no banco.
set -euo pipefail
cd "$(dirname "$0")/../.."
# O operador postgres do Supabase deve usar a API do pg_cron.
# Guarda estatica complementar: a integracao real exercita as mutacoes dos jobs.
if grep -Ein '(update[[:space:]]+cron[.]job|delete[[:space:]]+from[[:space:]]+cron[.]job)' scripts/testes/lancamento_fumaca_test.sh; then
  echo 'FALHA: mutacao direta em cron.job; use a API do pg_cron' >&2
  exit 1
fi
command() {
  if [[ ${1:-} == -v && ${2:-} == supabase ]]; then return 1; fi
  if [[ ${1:-} == -v && ${2:-} == psql ]]; then return 0; fi
  builtin command "$@"
}
# Protecao do teste: nunca executar banco, mesmo se faltar a checagem.
supabase() { echo 'ERRO: tentou acessar banco sem CLI' >&2; return 99; }
export -f command supabase
for script in scripts/testes/lancamento_fumaca_test.sh scripts/portao-verde.sh; do
  resultado=0
  saida=$(COTA_F17_LOCAL=1 bash "$script" 2>&1) || resultado=$?
  if [[ $resultado != 2 || $saida != *'FALHA: supabase indisponivel'* ]]; then
    printf 'FALHA: %s: status=%s; saida=%s\n' "$script" "$resultado" "$saida" >&2
    exit 1
  fi
done
echo 'PRE-REQUISITOS F17 OK'
