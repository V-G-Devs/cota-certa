#!/usr/bin/env bash
# Somente nomes e contagem; nunca consulta valores do Vault nem imprime respostas brutas.
set +x
set -euo pipefail
falhar() { printf '%s\n' "$1" >&2; exit 1; }
[[ $# == 1 ]] || falhar 'Uso: verificar_segredos.sh <project-ref>'
ref=$1
[[ "$ref" =~ ^[a-z0-9][a-z0-9-]*$ ]] || falhar 'FALHA referencia invalida'
supabase_bin=${SUPABASE_BIN:-supabase}
psql_bin=${PSQL_BIN:-psql}
python_bin=${PYTHON_BIN:-python3}
if [[ -z ${PYTHON_BIN:-} ]] && ! "$python_bin" --version >/dev/null 2>&1; then
  python_bin=python
fi
resposta=$("$supabase_bin" secrets list --remote="$ref" -o json 2>/dev/null) \
  || falhar 'FALHA consulta Edge'
nomes=$(printf '%s' "$resposta" | "$python_bin" -c '
import json, re, sys
itens = json.load(sys.stdin)
if not isinstance(itens, list): sys.exit(1)
for item in itens:
    if not isinstance(item, dict): sys.exit(1)
    nome = item.get("name")
    if not isinstance(nome, str) or not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", nome): sys.exit(1)
    print(nome)
' 2>/dev/null) || falhar 'FALHA resposta Edge'
unset resposta
nomes=${nomes//$'\r'/}
faltas=0
conferir() {
  local nome
  for nome in "$@"; do
    if [[ $'\n'"$nomes"$'\n' != *$'\n'"$nome"$'\n'* ]]; then
      printf 'FALTA %s\n' "$nome"
      faltas=1
    fi
  done
}
# CARIMBO_TEMPO_CREDENCIAL fica de fora: é opcional (só quando o emissor exige) e o Secret Sync não
# cria secret vazio. A Edge `carimbar_historico` já trata a ausência como sem credencial.
conferir URL_WEBHOOK_COTA ABACATEPAY_CHAVE_PUBLICA_HMAC CHAVE_CIFRA_CAMPOS \
  CARIMBO_TEMPO_URL CARIMBO_TEMPO_NOME CARIMBO_TEMPO_RAIZ_PEM \
  RESULTADO_URL_CAIXA RESULTADO_URL_COMUNITARIA CHAVE_PROXY_CAIXA TOKEN_SERVICO TOKEN_TAREFAS TAREFAS_TOKEN \
  VAPID_PUBLIC_KEY VAPID_PRIVATE_KEY VAPID_SUBJECT CHAVE_BORDA_PREVIA URL_PUBLICA URL_FUNCAO_PREVIA
permite_dev=0
[[ $'
'"$nomes"$'
' != *$'
ABACATEPAY_PERMITE_DEV
'* ]] || permite_dev=1
# Mesmo contrato da F17.1: servico libpq nomeado pelo ref, sem senha em arquivo.
export PGSERVICE="$ref" PGCONNECT_TIMEOUT=10
unset PGOPTIONS
nomes=$("$psql_bin" -X -w -A -t -v ON_ERROR_STOP=1 -c \
  'select name from vault.secrets order by name;' 2>/dev/null) || falhar 'FALHA consulta Vault'
nomes=${nomes//$'\r'/}
# F16 (revisão E1): chave de sandbox do AbacatePay só no ensaio, que tem o marcador `ambiente` no
# Vault. Na produção o marcador não existe e uma conexão `dev` confirmaria cotas com Pix simulado.
if [[ "$permite_dev" == 1 && $'
'"$nomes"$'
' != *$'
ambiente
'* ]]; then
  falhar 'FALHA ABACATEPAY_PERMITE_DEV fora do ensaio'
fi
conferir token_servico token_tarefas url_funcoes cifra_dispositivo cifra_chave_pix chave_dados_v1 chave_token_cota_v1
# A cobranca no grupo (0610) monta o link com app.url_publica; vazia, cai em cotacerta.app.
url=$("$psql_bin" -X -w -A -t -v ON_ERROR_STOP=1 -c \
  "select current_setting('app.url_publica', true);" 2>/dev/null) || falhar 'FALHA consulta app.url_publica'
url=${url//$'\r'/}
if [[ ! "$url" =~ ^https://[a-z0-9.-]+$ ]]; then
  printf 'FALTA app.url_publica\n'
  faltas=1
fi
unset url
contagem=$("$psql_bin" -X -w -A -t -v ON_ERROR_STOP=1 -c \
  "select count(*) from cron.job where command ~* '(eyJ|Bearer [A-Za-z0-9]|service_role|sb_secret_)';" \
  2>/dev/null) || falhar 'FALHA consulta cron.job'
contagem=${contagem//$'\r'/}
[[ "$contagem" =~ ^[0-9]+$ ]] || falhar 'FALHA resposta cron.job'
[[ "$contagem" == 0 ]] || falhar 'FALHA cron.job com possivel token literal'
[[ "$faltas" == 0 ]] || exit 1
printf 'SEGREDOS OK\n'
