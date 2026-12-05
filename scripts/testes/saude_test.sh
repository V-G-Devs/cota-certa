#!/usr/bin/env bash
# Contrato do saude.sh com psql simulado, sem rede: conexão escolhida, formatação e código de saída.
set -euo pipefail
cd "$(dirname "$0")/../.."
psql_fake() {
  [[ "$*" == *'-X'* && "$*" == *'-w'* && "$*" == *'ON_ERROR_STOP=1'* && "$*" == *'interno.saude_operacao()'* ]] || return 92
  case "$CENARIO" in
    local) [[ -z ${PGSERVICE:-} && $PGHOST == 127.0.0.1 && $PGPORT == 54322 ]] || return 93 ;;
    *) [[ ${PGSERVICE:-} == cota-certa-ensaio && -z ${PGHOST:-} ]] || return 94 ;;
  esac
  case "$CENARIO" in
    banco) printf 'psql: error: FATAL:  password authentication failed for user "eq_teste"
DETAIL:  detalhe confidencial
' >&2
           return 2 ;;
    funcao) printf 'ERROR:  permission denied for function saude_operacao
CONTEXT:  detalhe confidencial
' >&2
            return 1 ;;
    problema) printf 'cron_falhas_1h\tfechar_boloes=2\r\nfechamentos_atrasados\t1\r\nwebhooks_erro\t0\r\nok\tfalse\r\n' ;;
    sem_ok) printf 'fechamentos_atrasados\t0\n' ;;
    *) printf 'cron_falhas_1h\t0\nfechamentos_atrasados\t0\nok\ttrue\n' ;;
  esac
}
export -f psql_fake
export PSQL_BIN=psql_fake PGHOST=outro.exemplo PGPORT=1 PGSERVICE=outro
falhas=0
verificar() {
  local esperado=$1 mensagem=$2 status=0 saida
  shift 2
  saida=$(bash scripts/lancamento/saude.sh "$@" 2>&1) || status=$?
  if [[ $status != "$esperado" || "$saida" != *"$mensagem"* || "$saida" == *'detalhe confidencial'* ]]; then
    printf 'FALHA teste %s: status=%s; %s\n' "$CENARIO" "$status" "$saida"
    falhas=$((falhas + 1))
  else printf 'OK teste %s\n' "$CENARIO"; fi
}
CENARIO=local verificar 0 'SAUDE OK'
CENARIO=ok verificar 0 'SAUDE OK' cota-certa-ensaio
CENARIO=problema verificar 1 '!! cron_falhas_1h                 fechar_boloes=2' cota-certa-ensaio
CENARIO=problema verificar 1 'SAUDE COM PROBLEMAS' cota-certa-ensaio
CENARIO=problema verificar 1 '   webhooks_erro                  0' cota-certa-ensaio
CENARIO=banco verificar 2 'FALHA consulta de interno.saude_operacao() (cota-certa-ensaio): psql: error: FATAL:  password authentication failed for user "eq_teste"' cota-certa-ensaio
CENARIO=funcao verificar 2 'FALHA consulta de interno.saude_operacao() (cota-certa-ensaio): ERROR:  permission denied for function saude_operacao' cota-certa-ensaio
CENARIO=sem_ok verificar 2 'FALHA resposta sem o campo ok' cota-certa-ensaio
CENARIO=invalido verificar 2 'FALHA service inválido' 'service=outro host=x'
CENARIO=uso verificar 2 'Uso:' a b
[[ $falhas == 0 ]]
echo 'SAUDE: 10 testes OK'
