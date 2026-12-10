#!/usr/bin/env bash
# PGX-367: preparar os assets; Wrangler compila as Functions em _worker.js no workflow.
set -euo pipefail
raiz=$(cd "$(dirname "$0")/../.." && pwd)
web=${1:-"$raiz/app/build/web"}
painel=${2:-"$raiz/app/build/painel"}
for destino in "$web" "$painel"; do
  [[ -f "$destino/index.html" ]] || { echo 'FALHA build sem index.html' >&2; exit 1; }
  [[ ! -f "$destino/404.html" ]] || { echo 'FALHA 404.html desativa fallback SPA' >&2; exit 1; }
done
for destino in "$web" "$painel"; do
  cp "$raiz/hospedagem/_headers" "$raiz/hospedagem/_redirects" "$destino/"
done
cp "$raiz/hospedagem/_routes.json" "$web/"
# Fontes fora do diretorio publico e sem testes/imports exclusivos do Deno.
borda="$web/../borda/functions"
mkdir -p "$borda/b" "$borda/v" "$borda/api/caixa"
for arquivo in _metatags.ts _pagina.ts _seguranca.ts _proxy_caixa.ts 'b/[codigo].ts' 'v/[codigo].ts' 'api/caixa/[concurso].ts'; do
  cp "$raiz/hospedagem/functions/$arquivo" "$borda/$arquivo"
done
# F13.9 referencia esta capa, ainda ausente no app. Usar a marca sem dados pessoais.
if [[ ! -f "$web/og/verificacao.png" ]]; then
  cp "$web/og/convite-padrao.png" "$web/og/verificacao.png"
fi
