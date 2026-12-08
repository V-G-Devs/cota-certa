#!/usr/bin/env bash
# PGX-409: scripts/preparar-local.sh grava no Vault LOCAL url_funcoes, token_servico e
# token_tarefas com os mesmos tokens do arquivo de env das Edge, e repetir não troca os tokens.
# Ao final apaga esses três segredos do Vault local: rode scripts/preparar-local.sh de novo se usar.
# Manual (precisa do Supabase local ligado): COTA_F17_LOCAL=1 bash scripts/testes/preparar_local_test.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ ${COTA_F17_LOCAL:-} == 1 ]] || { echo 'Defina COTA_F17_LOCAL=1: este teste grava no Vault local.' >&2; exit 2; }
DB='host=127.0.0.1 port=54322 dbname=postgres user=postgres'
unset PGSERVICE PGHOST PGHOSTADDR PGPORT PGDATABASE PGUSER
consulta() {
  if command -v psql >/dev/null; then psql -X -w "$DB" -At "$@"
  else docker exec -i supabase_db_cota-certa psql -X -U postgres -d postgres -At "$@"; fi
}
segredo() { consulta -c "select decrypted_secret from vault.decrypted_secrets where name = '$1'" | tr -d '\r'; }
valor_env() { sed -n "s/^$1=//p" "$arquivo" | tr -d '\r'; }

tmp=$(mktemp -d)
arquivo="$tmp/edge.env"
limpar() {
  consulta -q -c "delete from vault.secrets where name in ('url_funcoes','token_servico','token_tarefas')" || true
  rm -rf "$tmp"
}
trap limpar EXIT
falhas=0
conferir() { # descrição, obtido, esperado
  if [[ $2 == "$3" ]]; then echo "ok    $1"; else echo "FALHOU $1 (obtido '$2')"; falhas=$((falhas + 1)); fi
}

ARQUIVO_ENV="$arquivo" bash scripts/preparar-local.sh >/dev/null
conferir 'url_funcoes aponta para o kong local' "$(segredo url_funcoes)" 'http://supabase_kong_cota-certa:8000/functions/v1'
conferir 'token_servico do Vault = TOKEN_SERVICO da Edge' "$(segredo token_servico)" "$(valor_env TOKEN_SERVICO)"
conferir 'token_tarefas do Vault = TOKEN_TAREFAS da Edge' "$(segredo token_tarefas)" "$(valor_env TOKEN_TAREFAS)"
conferir 'TAREFAS_TOKEN = TOKEN_TAREFAS' "$(valor_env TAREFAS_TOKEN)" "$(valor_env TOKEN_TAREFAS)"
conferir 'token com 64 hex' "$(valor_env TOKEN_SERVICO | grep -cE '^[0-9a-f]{64}$')" '1'

guarda=$( { echo "select set_config('carga.confirmo','sim',false), set_config('carga.ref','local',false);"; cat carga/_guarda_ensaio.sql; } | consulta 2>&1 || true)
conferir 'guarda da carga aceita o url_funcoes local' "$(grep -c 'nao e local' <<<"$guarda" || true)" '0'

antes=$(valor_env TOKEN_SERVICO)
ARQUIVO_ENV="$arquivo" bash scripts/preparar-local.sh >/dev/null
conferir 'repetir mantém o token' "$(valor_env TOKEN_SERVICO)" "$antes"
conferir 'repetir mantém o Vault igual ao arquivo' "$(segredo token_servico)" "$antes"
conferir 'um segredo de cada no Vault' "$(consulta -c "select count(*) from vault.secrets where name in ('url_funcoes','token_servico','token_tarefas')" | tr -d '\r')" '3'

if ! git check-ignore -q supabase/functions/.env.local; then
  echo 'FALHOU supabase/functions/.env.local (arquivo padrão dos tokens) não está no .gitignore'; falhas=$((falhas + 1))
fi
((falhas == 0)) && echo 'preparar_local: tudo ok'
exit "$falhas"
