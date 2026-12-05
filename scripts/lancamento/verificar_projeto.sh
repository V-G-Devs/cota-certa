#!/usr/bin/env bash
# Somente leitura. PGSERVICE e o project-ref usam o mesmo nome no arquivo local.
set -euo pipefail
falhar() { printf '%s\n' "$1" >&2; exit 1; }
[[ $# == 1 ]] || falhar 'Uso: verificar_projeto.sh <project-ref>'
ref=$1
[[ "$ref" =~ ^[a-z0-9][a-z0-9-]*$ ]] || falhar 'FALHA referência inválida'
supabase_bin=${SUPABASE_BIN:-supabase}
psql_bin=${PSQL_BIN:-psql}
python_bin=${PYTHON_BIN:-python3}
if [[ -z ${PYTHON_BIN:-} ]] && ! "$python_bin" --version >/dev/null 2>&1; then
  python_bin=python
fi
projetos=$("$supabase_bin" projects list -o json 2>/dev/null) || falhar 'FALHA consulta de projetos'
regiao=$(printf '%s' "$projetos" | "$python_bin" -c '
import json, sys
lista = json.load(sys.stdin)
if not isinstance(lista, list): sys.exit(1)
encontrados = [p for p in lista if isinstance(p, dict) and p.get("id") == sys.argv[1]]
if len(encontrados) > 1: sys.exit(1)
if not encontrados: print("AUSENTE")
elif not isinstance(encontrados[0].get("region"), str): sys.exit(1)
else: print(encontrados[0]["region"])
' "$ref" 2>/dev/null) || falhar 'FALHA resposta de projetos'
[[ "$regiao" != AUSENTE ]] || falhar 'FALHA projeto não encontrado'
[[ "$regiao" == sa-east-1 ]] || falhar 'FALHA região: esperado sa-east-1'
# Ignora PGSERVICE herdado para nao conferir outro projeto por acidente.
export PGSERVICE="$ref"
export PGCONNECT_TIMEOUT=10
# Nao deixar o ambiente do operador mascarar o fuso configurado no banco.
unset PGOPTIONS PGTZ
extensoes=$("$psql_bin" -X -w -A -t -v ON_ERROR_STOP=1 -c \
  'select extname from pg_catalog.pg_extension order by extname;' 2>/dev/null) \
  || falhar 'FALHA consulta de extensões'
extensoes=${extensoes//$'\r'/}
for extensao in pg_cron pg_net pgcrypto supabase_vault; do
  [[ $'\n'"$extensoes"$'\n' == *$'\n'"$extensao"$'\n'* ]] \
    || falhar "FALHA extensões: falta $extensao"
done
fuso=$("$psql_bin" -X -w -A -t -v ON_ERROR_STOP=1 -c \
  "select setting from pg_catalog.pg_settings where name = 'TimeZone';" 2>/dev/null) \
  || falhar 'FALHA consulta de fuso'
fuso=${fuso//$'\r'/}
[[ "$fuso" == America/Sao_Paulo ]] || falhar 'FALHA fuso: esperado America/Sao_Paulo'
printf 'OK região\nOK extensões\nOK fuso\n'
