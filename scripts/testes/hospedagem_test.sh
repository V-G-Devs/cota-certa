#!/usr/bin/env bash
# Contratos de empacotamento, sem Flutter, rede ou credenciais.
set -euo pipefail
cd "$(dirname "$0")/../.."
temporario=$(mktemp -d)
trap 'rm -rf "$temporario"' EXIT
mkdir -p "$temporario/web/og" "$temporario/painel"
printf '<html>fixture</html>' > "$temporario/web/index.html"
printf '<html>painel</html>' > "$temporario/painel/index.html"
printf 'capa-fixture' > "$temporario/web/og/convite-padrao.png"
bash scripts/lancamento/preparar_hospedagem.sh "$temporario/web" "$temporario/painel"
cmp hospedagem/_headers "$temporario/web/_headers"
cmp hospedagem/_redirects "$temporario/web/_redirects"
cmp hospedagem/_headers "$temporario/painel/_headers"
cmp hospedagem/_redirects "$temporario/painel/_redirects"
cmp hospedagem/_routes.json "$temporario/web/_routes.json"
cmp "$temporario/web/og/convite-padrao.png" "$temporario/web/og/verificacao.png"
[[ ! -e "$temporario/painel/functions" && ! -e "$temporario/painel/_routes.json" ]]
[[ ! -e "$temporario/web/functions/_pagina_test.ts" ]]
[[ ! -e "$temporario/borda/functions/_proxy_caixa_test.ts" ]]
for arquivo in _metatags.ts _pagina.ts _seguranca.ts _proxy_caixa.ts 'b/[codigo].ts' 'v/[codigo].ts' 'api/caixa/[concurso].ts'; do
  cmp "hospedagem/functions/$arquivo" "$temporario/borda/functions/$arquivo"
done
[[ $(find "$temporario/borda/functions" -type f | wc -l) -eq 7 ]]
touch "$temporario/web/404.html"
if bash scripts/lancamento/preparar_hospedagem.sh "$temporario/web" "$temporario/painel" >/dev/null 2>&1; then
  echo 'FALHA: 404.html desativa fallback SPA' >&2
  exit 1
fi
PY=python3; "$PY" -V >/dev/null 2>&1 || PY=python
"$PY" - <<'PY'
import json
from fnmatch import fnmatch
from pathlib import Path
headers = Path('hospedagem/_headers').read_text()
assert "Content-Security-Policy:" in headers
assert "https://*.supabase.co" in headers
assert '/flutter_service_worker.js\n  Cache-Control: no-store' in headers
assert '/index.html\n  Cache-Control: no-store' in headers
assert '/push_sw.js\n  Cache-Control: no-store' in headers
assert 'immutable' not in headers # Flutter nao gera nomes com hash.
regras = [l.split() for l in Path('hospedagem/_redirects').read_text().splitlines() if l.strip() and not l.startswith('#')]
# Pages aplica proxies antes dos assets, mesmo se o arquivo existe.
for asset in ('/flutter_bootstrap.js', '/main.dart.js', '/og/convite-padrao.png', '/assets/FontManifest.json', '/push_sw.js'):
    assert not any(fnmatch(asset, r[0]) for r in regras), f'proxy intercepta asset: {asset}'
assert any(fnmatch('/bolao/abc/pessoas', r[0]) and r[1:] == ['/index.html', '200'] for r in regras)
assert json.loads(Path('hospedagem/_routes.json').read_text()) == {'version': 1, 'include': ['/b/*', '/v/*', '/api/caixa/*'], 'exclude': []}
for ambiente in ('ensaio', 'producao'):
    texto = Path(f'.github/workflows/deploy-{ambiente}.yml').read_text()
    preparar = texto.index('bash scripts/lancamento/preparar_hospedagem.sh')
    # --outfile grava o pacote de upload (multipart), que o pages deploy nao le como _worker.js;
    # --outdir gera JavaScript em _worker.js/index.js (advanced mode em diretorio).
    compilar = texto.index('pages functions build app/build/borda/functions --outdir=app/build/web/_worker.js')
    assert '--outfile=app/build/web/_worker.js' not in texto
    publicar = texto.index('command: pages deploy . --project-name=')
    assert preparar < compilar < publicar
    assert 'workingDirectory: app/build/web' in texto
    assert 'workingDirectory: app/build/painel' in texto
for arquivo in ('.github/workflows/ci.yml', 'scripts/portao-verde.sh'):
    texto = Path(arquivo).read_text()
    assert 'deno test hospedagem/functions' in texto
    assert 'bash scripts/testes/hospedagem_test.sh' in texto
config = json.loads(Path('deno.json').read_text())
for ferramenta in ('fmt', 'lint'):
    assert 'hospedagem/functions/' in config[ferramenta]['include']
PY
echo 'HOSPEDAGEM OK'
