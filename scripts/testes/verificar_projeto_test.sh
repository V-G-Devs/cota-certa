#!/usr/bin/env bash
# Contrato e integracao do verificador com CLI/psql simulados, sem rede.
set -euo pipefail
cd "$(dirname "$0")/../.."
supabase_fake() {
  [[ "$*" == 'projects list -o json' ]] || return 90
  case "$CENARIO" in
    ausente) echo '[]';;
    cli) echo 'detalhe confidencial' >&2; return 1;;
    json) echo 'invalido';;
    regiao) echo '[{"id":"projeto-teste","region":"us-east-1"}]';;
    *) echo '[{"id":"outro","region":"us-east-1"},{"id":"projeto-teste","region":"sa-east-1"}]';;
  esac
}
psql_fake() {
  [[ "$PGSERVICE" == 'projeto-teste' ]] || return 91
  if [[ "$CENARIO" == override && ( -n ${PGOPTIONS:-} || -n ${PGTZ:-} ) ]]; then
    return 95
  fi
  [[ "$*" == *'-X'* && "$*" == *'ON_ERROR_STOP=1'* && "$*" == *'-w'* ]] || return 92
  case "$CENARIO" in ausente|regiao|cli|json) return 93;; esac
  if [[ "$CENARIO" == banco ]]; then echo 'detalhe confidencial' >&2; return 1; fi
  if [[ "$*" == *pg_extension* ]]; then
    for ext in pg_cron pg_net pgcrypto supabase_vault; do
      [[ "$CENARIO" == "sem_$ext" ]] || echo "$ext"
    done
  elif [[ "$*" == *pg_settings* ]]; then
    if [[ "$CENARIO" == fuso ]]; then echo UTC; else echo America/Sao_Paulo; fi
  else return 94; fi
}
export -f supabase_fake psql_fake
export SUPABASE_BIN=supabase_fake PSQL_BIN=psql_fake
falhas=0
verificar() {
  local esperado=$1 mensagem=$2 status=0 saida
  shift 2
  saida=$(bash scripts/lancamento/verificar_projeto.sh "$@" 2>&1) || status=$?
  if [[ $status != "$esperado" || "$saida" != *"$mensagem"* || "$saida" == *'detalhe confidencial'* ]] ||
     [[ "$esperado" == 0 && "$saida" != "$mensagem" ]]; then
    printf 'FALHA teste %s: status=%s; %s\n' "$CENARIO" "$status" "$saida"
    falhas=$((falhas + 1))
  else printf 'OK teste %s\n' "$CENARIO"; fi
}
export CENARIO=ausente
verificar 1 'FALHA projeto não encontrado' projeto-teste
CENARIO=regiao verificar 1 'FALHA região' projeto-teste
CENARIO=cli verificar 1 'FALHA consulta de projetos' projeto-teste
CENARIO=json verificar 1 'FALHA resposta de projetos' projeto-teste
for ext in pg_cron pg_net pgcrypto supabase_vault; do
  CENARIO="sem_$ext" verificar 1 "FALHA extensões: falta $ext" projeto-teste
done
CENARIO=fuso verificar 1 'FALHA fuso' projeto-teste
CENARIO=banco verificar 1 'FALHA consulta de extensões' projeto-teste
CENARIO=ok verificar 0 $'OK região\nOK extensões\nOK fuso' projeto-teste
PGOPTIONS='-c timezone=America/Sao_Paulo' PGTZ=America/Sao_Paulo \
  CENARIO=override verificar 0 $'OK região\nOK extensões\nOK fuso' projeto-teste
CENARIO=uso verificar 1 'Uso:'
CENARIO=invalido verificar 1 'FALHA referência inválida' 'ref service=outro'
[[ $falhas == 0 ]]
echo 'VERIFICAR PROJETO: 14 testes OK'
