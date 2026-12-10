#!/usr/bin/env bash
# Contrato, integracao CLI/psql e fumaca sem rede; apenas nomes ficticios/reais, sem valores.
set -euo pipefail
cd "$(dirname "$0")/../.."
export EDGE_NOMES='URL_WEBHOOK_COTA ABACATEPAY_CHAVE_PUBLICA_HMAC CHAVE_CIFRA_CAMPOS CARIMBO_TEMPO_URL CARIMBO_TEMPO_NOME CARIMBO_TEMPO_CREDENCIAL CARIMBO_TEMPO_RAIZ_PEM RESULTADO_URL_CAIXA RESULTADO_URL_COMUNITARIA CHAVE_PROXY_CAIXA TOKEN_SERVICO TOKEN_TAREFAS TAREFAS_TOKEN VAPID_PUBLIC_KEY VAPID_PRIVATE_KEY VAPID_SUBJECT CHAVE_BORDA_PREVIA URL_PUBLICA URL_FUNCAO_PREVIA'
export VAULT_NOMES='token_servico token_tarefas url_funcoes cifra_dispositivo cifra_chave_pix chave_dados_v1 chave_token_cota_v1'
supabase_fake() {
  [[ "$*" == 'secrets list --remote=projeto-teste -o json' ]] || return 90
  case "$CENARIO" in
    cli) echo 'DETALHE_PRIVADO' >&2; return 1;;
    json) echo '{}'; return;;
    vazio) echo '[]'; return;;
  esac
  printf '['
  local sep='' nome
  for nome in $EDGE_NOMES; do
    [[ "$CENARIO" == "sem_$nome" ]] && continue
    printf '%s{"name":"%s"}' "$sep" "$nome"; sep=,
  done
  [[ "$CENARIO" != dev_* ]] || printf ',{"name":"ABACATEPAY_PERMITE_DEV"}'
  printf ']'
}
psql_fake() {
  [[ "$PGSERVICE" == projeto-teste && "$*" == *'-X -w -A -t -v ON_ERROR_STOP=1'* ]] || return 91
  [[ -z ${PGOPTIONS:-} ]] || return 92
  [[ "$CENARIO" != banco ]] || { echo DETALHE_PRIVADO >&2; return 1; }
  if [[ "$*" == *'select name from vault.secrets'* ]]; then
    local nome
    for nome in $VAULT_NOMES; do
      [[ "$CENARIO" == "sem_$nome" ]] || echo "$nome"
    done
    [[ "$CENARIO" != dev_ensaio ]] || echo ambiente
  elif [[ "$*" == *"current_setting('app.url_publica', true)"* ]]; then
    case "$CENARIO" in sem_url_publica) echo;; url_http) echo http://ensaio.test;; *) echo https://ensaio.test;; esac
  elif [[ "$*" == *'from cron.job'* ]]; then
    case "$CENARIO" in cron) echo 1;; contagem) echo inesperado;; *) echo 0;; esac
  else return 93; fi
}
export -f supabase_fake psql_fake
export SUPABASE_BIN=supabase_fake PSQL_BIN=psql_fake CENARIO=ok
falhas=0
verificar() {
  local status=0 saida esperado=$1 mensagem=$2
  shift 2
  saida=$(bash scripts/lancamento/verificar_segredos.sh "$@" 2>&1) || status=$?
  if [[ "$status" != "$esperado" || "$saida" != *"$mensagem"* || "$saida" == *DETALHE_PRIVADO* ]] ||
     [[ "$esperado" == 0 && "$saida" != 'SEGREDOS OK' ]]; then
    printf 'FALHA %s: status=%s %s\n' "$CENARIO" "$status" "$saida"; falhas=$((falhas+1))
  else printf 'OK %s\n' "$CENARIO"; fi
}
CENARIO=vazio verificar 1 'FALTA URL_WEBHOOK_COTA' projeto-teste
# CARIMBO_TEMPO_CREDENCIAL é opcional: só existe quando o emissor do carimbo exige (a DigiCert não exige),
# e o Secret Sync do Infisical não cria secret com valor vazio.
OPCIONAIS=' CARIMBO_TEMPO_CREDENCIAL '
for nome in $EDGE_NOMES $VAULT_NOMES; do
  [[ "$OPCIONAIS" == *" $nome "* ]] && continue
  CENARIO="sem_$nome" verificar 1 "FALTA $nome" projeto-teste
done
CENARIO=sem_CARIMBO_TEMPO_CREDENCIAL verificar 0 'SEGREDOS OK' projeto-teste
CENARIO=cli verificar 1 'FALHA consulta Edge' projeto-teste
CENARIO=json verificar 1 'FALHA resposta Edge' projeto-teste
CENARIO=banco verificar 1 'FALHA consulta Vault' projeto-teste
CENARIO=cron verificar 1 'FALHA cron.job' projeto-teste
CENARIO=contagem verificar 1 'FALHA resposta cron.job' projeto-teste
# A cobranca no grupo monta o link com app.url_publica (0610); sem ela o ensaio apontaria para cotacerta.app.
CENARIO=sem_url_publica verificar 1 'FALTA app.url_publica' projeto-teste
CENARIO=url_http verificar 1 'FALTA app.url_publica' projeto-teste
CENARIO=ok verificar 0 'SEGREDOS OK' projeto-teste
# F16 (revisão E1): chave de sandbox do AbacatePay só no ensaio (Vault com marcador `ambiente`).
CENARIO=dev_producao verificar 1 'FALHA ABACATEPAY_PERMITE_DEV fora do ensaio' projeto-teste
CENARIO=dev_ensaio verificar 0 'SEGREDOS OK' projeto-teste
PGSERVICE=outro PGOPTIONS='-c search_path=public' CENARIO=ok verificar 0 'SEGREDOS OK' projeto-teste
CENARIO=uso verificar 1 'Uso:'
CENARIO=invalido verificar 1 'FALHA referencia' 'ref service=outro'
[[ $falhas == 0 ]]
echo 'VERIFICAR SEGREDOS: OK'
