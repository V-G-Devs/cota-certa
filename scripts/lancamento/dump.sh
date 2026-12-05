#!/usr/bin/env bash
# Backup cifrado antes de toda migração em produção (F17.9).
# Uso: dump.sh <service-do-pg_service.conf>   (o nome reservado "local" é o Supabase local 127.0.0.1:54322)
#
# pg_dump -Fc dos esquemas public e interno (estrutura e dados) e do esquema auth com dados SÓ de
# users, identities e mfa_factors (lista branca; public.perfil referencia auth.users).
# Grava FORA do repositório em $BACKUP_DIR (padrão ~/cota-certa-backups) como AAAA-MM-DD-HHMM.dump.age,
# cifrado com age para $BACKUP_AGE_RECIPIENT (chave pública; a privada nunca vai para o repo nem para o
# Infisical). Confere com pg_restore --list antes de cifrar e apaga o dump em claro.
# Senha nunca aqui: ~/.pgpass/PGPASSFILE (ou PGPASSWORD só no banco local).
# COTA_DUMP_SEM_CIFRA_TESTE=1 grava .dump sem cifra e só é aceito com o service "local" (teste de integração).
set -euo pipefail
falhar() { printf '%s\n' "$1" >&2; exit "${2:-2}"; }
[[ $# == 1 ]] || falhar 'Uso: dump.sh <service-do-pg_service.conf | local>'
service=$1
[[ "$service" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]] || falhar 'FALHA service inválido'
pg_dump_bin=${PG_DUMP_BIN:-pg_dump}
pg_restore_bin=${PG_RESTORE_BIN:-pg_restore}
psql_bin=${PSQL_BIN:-psql}
age_bin=${AGE_BIN:-age}

normalizar() { # caminho absoluto, sem .., minúsculo (Windows não diferencia caixa)
  local p=$1
  if command -v cygpath >/dev/null; then p=$(cygpath -u "$p"); fi
  realpath -m "$p" | tr '[:upper:]' '[:lower:]'
}
raiz=$(cd "$(dirname "$0")/../.." && pwd -P)
destino=${BACKUP_DIR:-$HOME/cota-certa-backups}
destino_n=$(normalizar "$destino")
raiz_n=$(normalizar "$raiz")
if [[ "$destino_n" == "$raiz_n" || "$destino_n" == "$raiz_n"/* ]]; then
  falhar 'FALHA destino dentro do repositório (defina BACKUP_DIR fora dele)'
fi

if [[ ${COTA_DUMP_SEM_CIFRA_TESTE:-} == 1 ]]; then
  [[ "$service" == local ]] || falhar 'FALHA modo sem cifra só no banco local'
  cifrar=0
else
  destinatario=${BACKUP_AGE_RECIPIENT:-}
  [[ -n "$destinatario" ]] || falhar 'FALHA sem destinatário age (defina BACKUP_AGE_RECIPIENT com a chave pública)'
  [[ "$destinatario" != AGE-SECRET-KEY-* ]] || falhar 'FALHA BACKUP_AGE_RECIPIENT parece chave privada; use a pública (age1...)'
  command -v "$age_bin" >/dev/null || falhar 'FALHA age indisponível'
  cifrar=1
fi

if [[ "$service" == local ]]; then
  unset PGSERVICE PGHOSTADDR
  export PGHOST=127.0.0.1 PGPORT=54322 PGDATABASE=postgres PGUSER=postgres
else
  # Só o service escolhido: nada herdado do ambiente aponta para outro banco.
  unset PGHOST PGHOSTADDR PGPORT PGDATABASE PGUSER
  export PGSERVICE="$service"
fi
export PGCONNECT_TIMEOUT=10

umask 077
mkdir -p "$destino"
chmod 700 "$destino" 2>/dev/null || true
nome=$(date +%Y-%m-%d-%H%M)
final="$destino/$nome.dump"
[[ $cifrar == 0 ]] || final="$final.age"
[[ ! -e "$final" ]] || falhar "FALHA já existe $final; aguarde o próximo minuto"
# Sobras de execução interrompida (SIGKILL, queda de energia): dump em claro que o trap não apagou.
for orfao in "$destino"/.*.dump.parcial; do
  [[ -e "$orfao" ]] || continue
  rm -f "$orfao"
  printf 'AVISO removido dump parcial órfão (em claro) %s\n' "$orfao" >&2
done
claro="$destino/.$nome.dump.parcial"
trap 'rm -f "$claro"' EXIT

# Lista branca do auth: só users, identities e mfa_factors levam dados (o restore só usa esses).
# Não dá para usar -t: no pg_dump, -t anula os -n. Então os dados de TODA outra tabela do auth da
# origem são excluídos, inclusive tabelas que versões novas do GoTrue criarem (sessões, tokens...).
consulta_auth="select pg_catalog.format('%I.%I', schemaname, tablename) from pg_catalog.pg_tables
 where schemaname = 'auth' and tablename not in ('users', 'identities', 'mfa_factors') order by 1"
auth_fora=$("$psql_bin" -X -w -A -t -v ON_ERROR_STOP=1 -c "$consulta_auth" 2>/dev/null) \
  || falhar "FALHA leitura das tabelas do auth ($service)" 1
excluir=()
while read -r t; do
  t=${t//$'\r'/}
  if [[ -n "$t" ]]; then excluir+=("--exclude-table-data=$t"); fi
done <<<"$auth_fora"
"$pg_dump_bin" -w -Fc -n public -n interno -n auth "${excluir[@]}" -f "$claro" \
  || falhar "FALHA pg_dump ($service)" 1
if ! lista=$("$pg_restore_bin" --list "$claro" 2>/dev/null) \
  || ! grep -q 'TABLE DATA public evento_auditoria' <<<"$lista" \
  || ! grep -q 'TABLE DATA public pagamento' <<<"$lista"; then
  falhar 'FALHA dump não abre com pg_restore --list' 1
fi

if [[ $cifrar == 1 ]]; then
  "$age_bin" -r "$destinatario" -o "$final" "$claro" || { rm -f "$final"; falhar 'FALHA age não cifrou o dump' 1; }
  [[ -s "$final" ]] || { rm -f "$final"; falhar 'FALHA arquivo cifrado vazio' 1; }
  rm -f "$claro"
else
  mv "$claro" "$final"
fi
chmod 600 "$final" 2>/dev/null || true
echo "DUMP OK $final"
