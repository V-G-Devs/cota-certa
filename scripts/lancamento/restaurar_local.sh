#!/usr/bin/env bash
# Restauração testada de um dump do dump.sh (F17.9), SOMENTE no Supabase LOCAL (127.0.0.1:54322).
# Uso: restaurar_local.sh <arquivo.dump | arquivo.dump.age>
#
# 1. .age: decifra com a identidade em $AGE_IDENTITY (arquivo da chave privada, fora do repositório).
# 2. Gera o SQL dos dados (pg_restore --data-only) num arquivo temporário ANTES de tocar o banco: um dump
#    corrompido falha aqui, sem reset e sem transação parcial.
#    Depois, supabase db reset --no-seed: as migrações recriam estrutura, funções, policies e jobs do pg_cron.
# 3. Numa única transação, com session_replication_role = replica (gatilhos e FKs não disparam):
#    TRUNCATE de public/interno (as migrações já gravam linhas, ex.: config_loteria, documento_legal),
#    TRUNCATE auth.users CASCADE e pg_restore --data-only só de public, interno e auth.users/identities/
#    mfa_factors. Gatilhos desligados preservam a cadeia de hashes original de evento_auditoria, não
#    enfileiram carimbo de tempo de novo e não recriam perfil por auth.users.
# 4. Confere a cadeia de auditoria de cada bolão e roda a parte estrutural da fumaca.sql
#    (-v contexto=restauracao, PGX-400): o dump pode ter config v2+, flags e dados reais. Imprime RESTAURACAO OK.
# Senha nunca aqui: ~/.pgpass/PGPASSFILE ou PGPASSWORD (só banco local).
set -euo pipefail
falhar() { printf '%s\n' "$1" >&2; exit "${2:-2}"; }
[[ $# == 1 ]] || falhar 'Uso: restaurar_local.sh <arquivo.dump | arquivo.dump.age>'
arquivo=$1
[[ -f "$arquivo" ]] || falhar 'FALHA arquivo inexistente' 1

# Alvo fixo: qualquer variável apontando para outro banco é recusada, não ignorada.
local_host() { [[ -z "$1" || "$1" == 127.0.0.1 || "$1" == localhost ]]; }
if [[ -n ${PGSERVICE:-} ]] || ! local_host "${PGHOST:-}" || ! local_host "${PGHOSTADDR:-}" \
  || [[ -n ${PGPORT:-} && ${PGPORT} != 54322 ]] || [[ -n ${PGDATABASE:-} && ${PGDATABASE} != postgres ]]; then
  falhar 'FALHA alvo não local: restaurar_local.sh só restaura no Supabase local (127.0.0.1:54322)'
fi
unset PGSERVICE PGHOSTADDR
export PGHOST=127.0.0.1 PGPORT=54322 PGDATABASE=postgres PGUSER=postgres PGCONNECT_TIMEOUT=10

pg_restore_bin=${PG_RESTORE_BIN:-pg_restore}
psql_bin=${PSQL_BIN:-psql}
supabase_bin=${SUPABASE_BIN:-supabase}
age_bin=${AGE_BIN:-age}
if [[ "$arquivo" == *.age ]]; then
  [[ -n ${AGE_IDENTITY:-} && -f ${AGE_IDENTITY:-} ]] || falhar 'FALHA defina AGE_IDENTITY com o arquivo da chave privada age'
  command -v "$age_bin" >/dev/null || falhar 'FALHA age indisponível'
fi
raiz=$(cd "$(dirname "$0")/../.." && pwd -P)

umask 077
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
dump=$arquivo
if [[ "$arquivo" == *.age ]]; then
  dump="$tmp/restaurar.dump"
  "$age_bin" -d -i "$AGE_IDENTITY" -o "$dump" "$arquivo" || falhar 'FALHA age não decifrou o arquivo' 1
fi
"$pg_restore_bin" --list "$dump" >"$tmp/lista_completa" 2>/dev/null || falhar 'FALHA arquivo não é um dump válido' 1
# Formato da linha: "<id>; <oid> <oid> TABLE DATA <esquema> <tabela> <dono>".
grep -E '^[0-9]+; [0-9]+ [0-9]+ (TABLE DATA (public|interno) |TABLE DATA auth (users|identities|mfa_factors) |SEQUENCE SET (public|interno) )' \
  "$tmp/lista_completa" >"$tmp/lista" || true
grep -q 'TABLE DATA public evento_auditoria' "$tmp/lista" || falhar 'FALHA dump sem dados de public.evento_auditoria' 1

psql_local() { "$psql_bin" -X -w -v ON_ERROR_STOP=1 "$@"; }
dados_sql="$tmp/dados.sql"
"$pg_restore_bin" --data-only --no-owner --no-privileges -L "$tmp/lista" -f "$dados_sql" "$dump" 2>"$tmp/erro_restore" \
  || { head -c 400 "$tmp/erro_restore" >&2; falhar 'FALHA pg_restore dos dados' 1; }
{
  cat <<'SQL'
set client_min_messages = warning;
set session_replication_role = replica;
do $$
declare v_tabelas text;
begin
  select pg_catalog.string_agg(c.oid::regclass::text, ', ') into v_tabelas
    from pg_catalog.pg_class c
   where c.relnamespace in ('public'::regnamespace, 'interno'::regnamespace)
     and c.relkind in ('r', 'p') and not c.relispartition;
  execute 'truncate table ' || v_tabelas || ', auth.users cascade';
end $$;
SQL
  printf '\ir %s\n' "$(basename "$dados_sql")"
  echo 'set session_replication_role = origin;'
} >"$tmp/restaurar.sql"

(cd "$raiz" && "$supabase_bin" db reset --no-seed --yes) || falhar 'FALHA supabase db reset local' 1

# SQL completo já em disco: falha no meio do pg_restore nunca chega a uma transação parcial.
psql_local -q --single-transaction -o /dev/null -f "$tmp/restaurar.sql" || falhar 'FALHA psql ao aplicar os dados' 1

quebras=$(psql_local -A -t -c "select count(*) from public.bolao b where interno.primeira_quebra_cadeia(b.id) is not null") \
  || falhar 'FALHA conferência da cadeia de auditoria' 1
[[ ${quebras//[$'\r\n ']/} == 0 ]] || falhar "FALHA cadeia de auditoria quebrada em $quebras bolão(ões)" 1

psql_local -v contexto=restauracao -f "$raiz/scripts/lancamento/fumaca.sql" >"$tmp/fumaca" 2>&1 || { cat "$tmp/fumaca" >&2; falhar 'FALHA fumaca.sql' 1; }
grep -q 'FUMACA ESTRUTURAL OK' "$tmp/fumaca" || { cat "$tmp/fumaca" >&2; falhar 'FALHA fumaca.sql sem FUMACA ESTRUTURAL OK' 1; }
echo 'RESTAURACAO OK'
