#!/usr/bin/env bash
# Contrato do dump.sh e do restaurar_local.sh (F17.9) com comandos simulados, sem rede e sem banco.
set -euo pipefail
cd "$(dirname "$0")/../.."
raiz=$PWD
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export REGISTRO="$tmp/chamadas"
# Simulados: registram a chamada; nenhum toca banco, rede ou o Supabase local de verdade.
pg_dump_fake() {
  echo "pg_dump ${PGSERVICE:-} $*" >>"$REGISTRO"
  [[ ${PGSERVICE:-} == cota-certa-ensaio && -z ${PGHOST:-} && "$*" == *'-w'* && "$*" == *'-Fc'* ]] || return 91
  [[ "$*" == *'-n public'* && "$*" == *'-n interno'* && "$*" == *'-n auth'* ]] || return 92
  # -t anularia os -n (doc do pg_dump 17); lista branca do auth = excluir dados de todo o resto do auth.
  [[ "$*" != *' -t '* ]] || return 96
  [[ "$*" == *'--exclude-table-data=auth.sessions'* && "$*" == *'--exclude-table-data=auth.tabela_nova'* ]] || return 97
  [[ "$*" != *'auth.users'* && "$*" != *'auth.identities'* && "$*" != *'auth.mfa_factors'* ]] || return 98
  local saida='' anterior=''
  for a in "$@"; do [[ $anterior == -f ]] && saida=$a; anterior=$a; done
  printf 'DUMP-EM-CLARO' >"$saida"
}
pg_restore_fake() {
  echo "pg_restore $*" >>"$REGISTRO"
  if [[ "$1" == --list ]]; then
    [[ ${CENARIO:-} != lista_ruim ]] || { echo 'pg_restore: error: input file does not appear to be a valid archive' >&2; return 1; }
    printf '1; 0 1 TABLE DATA public evento_auditoria postgres\n2; 0 2 TABLE DATA public pagamento postgres\n'
    return
  fi
  [[ "$*" == *'--data-only'* && "$*" == *' -L '* ]] || return 93
  local saida='' anterior=''
  for a in "$@"; do [[ $anterior == -f ]] && saida=$a; anterior=$a; done
  [[ -n $saida && $saida != - ]] || return 99 # o SQL vai para arquivo antes do psql
  printf 'COPY public.pagamento FROM stdin;\n' >"$saida"
  # Falha no meio: metade do SQL já foi escrita; nada pode chegar ao psql.
  [[ ${CENARIO:-} != restore_falha ]] || { echo 'pg_restore: error: corrompido' >&2; return 1; }
  printf '\\.\n' >>"$saida"
}
age_fake() {
  echo "age $*" >>"$REGISTRO"
  local saida='' entrada='' anterior=''
  for a in "$@"; do [[ $anterior == -o ]] && saida=$a; anterior=$a; entrada=$a; done
  [[ "$*" == *"-r $BACKUP_AGE_RECIPIENT"* ]] || return 94
  [[ $(cat "$entrada") == DUMP-EM-CLARO ]] || return 95
  printf 'CIFRADO' >"$saida"
}
supabase_fake() { echo "supabase $*" >>"$REGISTRO"; }
psql_fake() {
  echo "psql $*" >>"$REGISTRO"
  if [[ "$*" == *'pg_tables'* ]]; then # tabelas do auth na origem (dump.sh)
    printf 'auth.sessions\nauth.refresh_tokens\nauth.tabela_nova\n'
  elif [[ "$*" == *'primeira_quebra_cadeia'* ]]; then echo 0
  elif [[ "$*" == *'fumaca.sql'* ]]; then
    # Restauração confere só a estrutura (PGX-400): o dump pode ter config v2+, flags e dados reais.
    [[ "$*" == *'contexto=restauracao'* ]] && echo 'FUMACA ESTRUTURAL OK' || echo 'FUMACA OK'
  fi
}
export -f pg_dump_fake pg_restore_fake age_fake supabase_fake psql_fake
export PG_DUMP_BIN=pg_dump_fake PG_RESTORE_BIN=pg_restore_fake AGE_BIN=age_fake SUPABASE_BIN=supabase_fake PSQL_BIN=psql_fake
export BACKUP_DIR="$tmp/backups" BACKUP_AGE_RECIPIENT=age1testeficticio0000000000000000000000000000000000000000000
unset PGSERVICE PGHOST PGPORT PGHOSTADDR PGDATABASE PGUSER COTA_DUMP_SEM_CIFRA_TESTE AGE_IDENTITY
falhas=0
verificar() { # nome status-esperado mensagem script args...
  local nome=$1 esperado=$2 mensagem=$3 status=0 saida
  shift 3
  : >"$REGISTRO"
  saida=$(bash "$@" 2>&1) || status=$?
  if [[ $status != "$esperado" || "$saida" != *"$mensagem"* ]]; then
    printf 'FALHA teste %s: status=%s; %s\n' "$nome" "$status" "$saida"
    falhas=$((falhas + 1))
  else printf 'OK teste %s\n' "$nome"; fi
}
nada_chamado() { # recusas não podem chegar a pg_dump, age, reset nem psql
  if [[ -s "$REGISTRO" ]]; then
    printf 'FALHA teste %s: chamou comandos: %s\n' "$1" "$(tr '\n' ';' <"$REGISTRO")"
    falhas=$((falhas + 1))
  fi
}
R=scripts/lancamento/restaurar_local.sh
D=scripts/lancamento/dump.sh

# restaurar_local.sh
verificar inexistente 1 'FALHA arquivo inexistente' $R /nao/existe.dump; nada_chamado inexistente
printf 'x' >"$tmp/a.dump"
PGHOST=db.exemplo.com verificar alvo_host 2 'FALHA alvo não local' $R "$tmp/a.dump"; nada_chamado alvo_host
PGSERVICE=cota-certa verificar alvo_service 2 'FALHA alvo não local' $R "$tmp/a.dump"; nada_chamado alvo_service
PGPORT=5432 verificar alvo_porta 2 'FALHA alvo não local' $R "$tmp/a.dump"; nada_chamado alvo_porta
printf 'x' >"$tmp/a.dump.age"
verificar sem_identidade 2 'FALHA defina AGE_IDENTITY' $R "$tmp/a.dump.age"; nada_chamado sem_identidade
CENARIO=lista_ruim verificar arquivo_invalido 1 'FALHA arquivo não é um dump válido' $R "$tmp/a.dump"
grep -q '^supabase' "$REGISTRO" && { echo 'FALHA teste arquivo_invalido: resetou com dump inválido'; falhas=$((falhas + 1)); }
verificar uso_restaurar 2 'Uso:' $R
CENARIO=restore_falha verificar restore_falha 1 'FALHA pg_restore dos dados' $R "$tmp/a.dump"
grep -q '^psql.*single-transaction' "$REGISTRO" && { echo 'FALHA teste restore_falha: psql aplicou SQL parcial'; falhas=$((falhas + 1)); }
verificar restaurar_ok 0 'RESTAURACAO OK' $R "$tmp/a.dump"
ordem=$(grep -oE '^(supabase db reset --no-seed|psql .*single-transaction|psql .*fumaca)' "$REGISTRO" \
  | sed -E 's/^supabase.*/reset/; s/.*single-transaction.*/dados/; s/.*fumaca.*/fumaca/' | tr '\n' ' ')
[[ $ordem == 'reset dados fumaca ' ]] || { echo "FALHA teste restaurar_ok: ordem $ordem"; falhas=$((falhas + 1)); }
grep -q '^psql .*contexto=restauracao.*fumaca' "$REGISTRO" || { echo 'FALHA teste restaurar_ok: fumaca sem contexto=restauracao'; falhas=$((falhas + 1)); }

# dump.sh
BACKUP_DIR="$raiz/backups" verificar destino_repo 2 'FALHA destino dentro do repositório' $D cota-certa-ensaio; nada_chamado destino_repo
BACKUP_DIR="$raiz" verificar destino_raiz 2 'FALHA destino dentro do repositório' $D cota-certa-ensaio; nada_chamado destino_raiz
BACKUP_DIR="$raiz/scripts/../../$(basename "$raiz")/x" verificar destino_relativo 2 'FALHA destino dentro do repositório' $D cota-certa-ensaio; nada_chamado destino_relativo
BACKUP_DIR=./x verificar destino_ponto 2 'FALHA destino dentro do repositório' $D cota-certa-ensaio; nada_chamado destino_ponto
if command -v cygpath >/dev/null; then # D:\dev\... com barra invertida
  BACKUP_DIR="$(cygpath -w "$raiz")\\x" verificar destino_windows 2 'FALHA destino dentro do repositório' $D cota-certa-ensaio; nada_chamado destino_windows
fi
BACKUP_DIR="$(tr '[:lower:]' '[:upper:]' <<<"$raiz")/x" verificar destino_maiusculas 2 'FALHA destino dentro do repositório' $D cota-certa-ensaio; nada_chamado destino_maiusculas
[[ ! -e "$raiz/backups" && ! -e "$raiz/x" ]] || { echo 'FALHA teste destino_repo: criou diretório no repositório'; falhas=$((falhas + 1)); }
BACKUP_AGE_RECIPIENT='' verificar sem_destinatario 2 'FALHA sem destinatário age' $D cota-certa-ensaio; nada_chamado sem_destinatario
BACKUP_AGE_RECIPIENT='AGE-SECRET-KEY-1FICTICIO' verificar chave_privada 2 'FALHA BACKUP_AGE_RECIPIENT parece chave privada' $D cota-certa-ensaio; nada_chamado chave_privada
verificar service_invalido 2 'FALHA service inválido' $D 'service=outro host=x'; nada_chamado service_invalido
verificar service_opcao 2 'FALHA service inválido' $D '-h'; nada_chamado service_opcao
verificar uso_dump 2 'Uso:' $D
COTA_DUMP_SEM_CIFRA_TESTE=1 verificar sem_cifra_remoto 2 'FALHA modo sem cifra só no banco local' $D cota-certa-ensaio; nada_chamado sem_cifra_remoto
AGE_BIN=nao_existe_age verificar sem_age 2 'FALHA age indisponível' $D cota-certa-ensaio; nada_chamado sem_age
mkdir -p "$BACKUP_DIR"; printf 'DUMP-EM-CLARO' >"$BACKUP_DIR/.2026-01-01-0000.dump.parcial" # sobra de SIGKILL
PGHOST=outro.exemplo verificar dump_ok 0 'DUMP OK' $D cota-certa-ensaio
[[ ! -e "$BACKUP_DIR/.2026-01-01-0000.dump.parcial" ]] || { echo 'FALHA teste dump_ok: dump parcial órfão ficou'; falhas=$((falhas + 1)); }
cifrados=("$BACKUP_DIR"/*.dump.age)
if [[ ${#cifrados[@]} != 1 || ! -f ${cifrados[0]} || $(cat "${cifrados[0]}") != CIFRADO ]]; then
  echo 'FALHA teste dump_ok: arquivo cifrado ausente'; falhas=$((falhas + 1))
elif [[ ! $(basename "${cifrados[0]}") =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{4}\.dump\.age$ ]]; then
  echo "FALHA teste dump_ok: nome fora do padrão: ${cifrados[0]}"; falhas=$((falhas + 1))
fi
if grep -rl DUMP-EM-CLARO "$BACKUP_DIR" >/dev/null 2>&1 || compgen -G "$BACKUP_DIR/*.dump" >/dev/null; then
  echo 'FALHA teste dump_ok: sobrou dump em claro'; falhas=$((falhas + 1))
fi
grep -q '^pg_restore --list' "$REGISTRO" || { echo 'FALHA teste dump_ok: não conferiu com pg_restore --list'; falhas=$((falhas + 1)); }
rm -rf "$BACKUP_DIR"
CENARIO=lista_ruim verificar dump_lista_ruim 1 'FALHA dump não abre com pg_restore --list' $D cota-certa-ensaio
if compgen -G "$BACKUP_DIR/*" >/dev/null; then echo 'FALHA teste dump_lista_ruim: sobrou arquivo'; falhas=$((falhas + 1)); fi
grep -q '^age' "$REGISTRO" && { echo 'FALHA teste dump_lista_ruim: cifrou dump inválido'; falhas=$((falhas + 1)); }

[[ $falhas == 0 ]] || { echo "BACKUP: $falhas falhas"; exit 1; }
echo 'BACKUP: testes OK'
