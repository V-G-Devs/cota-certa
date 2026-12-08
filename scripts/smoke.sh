#!/usr/bin/env bash
# Teste de fumaça pós-deploy do Cota Certa. Só leitura: não cria nem altera nada.
# Variáveis obrigatórias: SITE_URL, SUPABASE_URL, SUPABASE_ANON_KEY (chave pública).
# Opcionais: CHECAR_ROTAS_SPA=1 (rota desconhecida também serve o app, como no Cloudflare Pages)
#            BOLAO_SMOKE=<codigo> (prévia Open Graph de /b/<codigo> para o WhatsApp)
set -uo pipefail

: "${SITE_URL:?defina SITE_URL}" "${SUPABASE_URL:?defina SUPABASE_URL}" "${SUPABASE_ANON_KEY:?defina SUPABASE_ANON_KEY}"
SITE_URL=${SITE_URL%/}
SUPABASE_URL=${SUPABASE_URL%/}
falhas=0

TENTATIVAS=${SMOKE_TENTATIVAS:-3}
ESPERA=${SMOKE_ESPERA:-5}

checar() { # descrição, comando que deve dar certo; repete porque CDN e Supabase levam segundos para estabilizar
  local desc=$1; shift
  local i
  for ((i = 1; i <= TENTATIVAS; i++)); do
    if "$@"; then echo "ok    $desc"; return 0; fi
    ((i < TENTATIVAS)) && sleep "$ESPERA"
  done
  echo "FALHOU $desc"
  falhas=$((falhas + 1))
}

http_status() { # url [args extras do curl]
  local url=$1; shift
  curl -sS -o /dev/null -w '%{http_code}' --max-time 15 "$@" "$url" 2>/dev/null || echo 000
}

site_e_o_app() {
  local html
  html=$(curl -fsS --max-time 15 "$SITE_URL/" 2>/dev/null) || return 1
  grep -q "flutter_bootstrap.js" <<<"$html"
}

rota_spa() { [[ "$(http_status "$SITE_URL/rota-de-fumaca-inexistente")" == 200 ]]; }
auth_saudavel() { [[ "$(http_status "$SUPABASE_URL/auth/v1/health" -H "apikey: $SUPABASE_ANON_KEY")" == 200 ]]; }
# A raiz /rest/v1/ do Supabase hospedado só aceita chave secreta. Com a pública, uma tabela inexistente
# responde 404 PGRST205 (PostgREST no ar e chave aceita); chave errada dá 401.
rest_aceita_chave() {
  local corpo
  corpo=$(curl -sS --max-time 15 -H "apikey: $SUPABASE_ANON_KEY" "$SUPABASE_URL/rest/v1/tabela_de_fumaca_inexistente?select=1" 2>/dev/null) || return 1
  grep -q '"PGRST205"' <<<"$corpo"
}

previa_open_graph() {
  local html
  html=$(curl -fsS --max-time 15 -A 'WhatsApp/2.23.20.0 A' "$SITE_URL/b/$BOLAO_SMOKE" 2>/dev/null) || return 1
  grep -q 'property="og:title"' <<<"$html" && grep -q 'property="og:image"' <<<"$html"
}

echo "Fumaça: site $SITE_URL · supabase $SUPABASE_URL"
checar "site responde e serve o app Flutter" site_e_o_app
[[ "${CHECAR_ROTAS_SPA:-}" == 1 ]] && checar "rota desconhecida serve o app (SPA)" rota_spa
checar "Auth do Supabase saudável" auth_saudavel
checar "REST aceita a chave pública" rest_aceita_chave
[[ -n "${BOLAO_SMOKE:-}" ]] && checar "prévia Open Graph de /b/$BOLAO_SMOKE" previa_open_graph

if ((falhas > 0)); then
  echo "FUMACA FALHOU ($falhas)"
  exit 1
fi
echo "FUMACA OK"
