#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/web/assets" "$tmp/painel"
printf 'arquivo publico' > "$tmp/web/assets/com espaco"
verificar() { bash scripts/lancamento/verificar_build.sh "$@"; }
falha() {
  local status=0 saida
  saida=$(verificar "$@" 2>&1) || status=$?
  [[ "$status" == 1 && "$saida" == *'FALHA segredo no build'* ]] || {
    echo "FALHOU: esperava rejeicao com codigo 1, recebido $status: $saida"; exit 1;
  }
}
for marcador in '"role":"service_role"' sb_secret_0123456789abcdefghij CHAVE_CIFRA_CAMPOS VAPID_PRIVATE_KEY TAREFAS_TOKEN; do
  printf '%s' "$marcador" > "$tmp/painel/main.dart.js"
  falha "$tmp/web" "$tmp/painel"
done
# JWT sintetico, sem assinatura nem credencial real; role escapado no JSON.
payload=$(printf '%s' '{"role":"service\u005frole"}' | base64 | tr -d '=\n\r' | tr '/+' '_-')
printf 'prefixo "e30.%s.assinatura"' "$payload" > "$tmp/painel/main.dart.js"
falha "$tmp/web" "$tmp/painel"
printf 'a.b=x.e30.%s.assinatura' "$payload" > "$tmp/painel/main.dart.js"
falha "$tmp/painel"
printf '\0sb_secret_0123456789abcdefghij' > "$tmp/painel/main.dart.js"
falha "$tmp/painel"
for literal in sb_secret_ '"sb_secret_"' "'sb_secret_'" 'B.d.bd(a,"sb_secret_"); service_role'; do
  printf '%s' "$literal" > "$tmp/painel/main.dart.js"
  [[ $(verificar "$tmp/painel") == 'BUILD LIMPO' ]]
done
printf 'sb_publishable_fixture VAPID_PUBLIC_KEY' > "$tmp/painel/main.dart.js"
printf 'arquivo publico' > "$tmp/web/assets/com espaco"
[[ $(verificar "$tmp/web" "$tmp/painel") == 'BUILD LIMPO' ]]
falha "$tmp/inexistente"
falha
mkdir "$tmp/vazio"
falha "$tmp/vazio"
echo 'TESTES BUILD OK'
