#!/usr/bin/env bash
# Testes do scripts/smoke.sh. Precisa do Supabase local no ar e de app/build/web construído.
# Uso: scripts/testes/smoke_test.sh
set -uo pipefail
cd "$(dirname "$0")/../.."
SMOKE=scripts/smoke.sh
PY=python3; python3 -V >/dev/null 2>&1 || PY=python
PORTA_APP=8787
PORTA_FALSO=8788
falhas=0
export SMOKE_TENTATIVAS=2 SMOKE_ESPERA=1   # falhas esperadas terminam rápido

ok()   { echo "ok   - $1"; }
erro() { echo "FALHA- $1"; falhas=$((falhas + 1)); }

espera_falha() { # nome, comando...
  local nome=$1; shift
  if "$@" >/tmp/smoke_saida.txt 2>&1; then erro "$nome (passou, devia falhar)"; else ok "$nome"; fi
}
espera_sucesso() {
  local nome=$1; shift
  if "$@" >/tmp/smoke_saida.txt 2>&1; then ok "$nome"; else erro "$nome"; cat /tmp/smoke_saida.txt; fi
}

CHAVE=${SUPABASE_ANON_KEY_LOCAL:?defina SUPABASE_ANON_KEY_LOCAL (chave publicável do supabase status)}
LOCAL=http://127.0.0.1:54321

# servidores: o build real do app e um site falso que não é o app Flutter
$PY -m http.server $PORTA_APP --directory app/build/web >/dev/null 2>&1 & S1=$!
FALSO=$(mktemp -d); echo '<html><body>outro site</body></html>' > "$FALSO/index.html"
$PY -m http.server $PORTA_FALSO --directory "$FALSO" >/dev/null 2>&1 & S2=$!
# Supabase "hospedado" falso: a raiz /rest/v1/ só aceita chave secreta (401 para a pública, como no
# Supabase hospedado desde 2026); uma tabela inexistente responde 404 PGRST205 só com a chave certa.
cat > "$FALSO/supabase_falso.py" <<'PY'
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
CHAVE = sys.argv[2]
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def responder(self, status, corpo):
        dados = json.dumps(corpo).encode()
        self.send_response(status); self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(dados))); self.end_headers(); self.wfile.write(dados)
    def do_GET(self):
        chave_ok = self.headers.get('apikey') == CHAVE
        if self.path.startswith('/auth/v1/health'):
            return self.responder(200, {'name': 'GoTrue'})
        if not chave_ok:
            return self.responder(401, {'message': 'Invalid API key'})
        if self.path.split('?')[0] in ('/rest/v1/', '/rest/v1'):
            return self.responder(401, {'message': 'Secret API key required'})
        if self.path.startswith('/rest/v1/'):
            return self.responder(404, {'code': 'PGRST205', 'message': 'Could not find the table'})
        return self.responder(404, {})
HTTPServer(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
PY
PORTA_HOSPEDADO=8789
$PY "$FALSO/supabase_falso.py" $PORTA_HOSPEDADO chave-hospedada >/dev/null 2>&1 & S3=$!
trap 'kill $S1 $S2 $S3 2>/dev/null; rm -rf "$FALSO"' EXIT
sleep 2

espera_falha   "sem variáveis obrigatórias" env -i PATH="$PATH" bash $SMOKE
espera_falha   "site fora do ar"            env SITE_URL=http://127.0.0.1:9 SUPABASE_URL=$LOCAL SUPABASE_ANON_KEY=$CHAVE bash $SMOKE
espera_falha   "site no ar mas não é o app" env SITE_URL=http://127.0.0.1:$PORTA_FALSO SUPABASE_URL=$LOCAL SUPABASE_ANON_KEY=$CHAVE bash $SMOKE
espera_falha   "supabase fora do ar"        env SITE_URL=http://127.0.0.1:$PORTA_APP SUPABASE_URL=http://127.0.0.1:9 SUPABASE_ANON_KEY=$CHAVE bash $SMOKE
# "chave pública errada" só no falso hospedado: o Supabase local (CLI 3.x) aceita qualquer apikey.
HOSPEDADO=http://127.0.0.1:$PORTA_HOSPEDADO
espera_sucesso "hospedado: raiz do REST exige chave secreta, mas a pública vale" env SITE_URL=http://127.0.0.1:$PORTA_APP SUPABASE_URL=$HOSPEDADO SUPABASE_ANON_KEY=chave-hospedada bash $SMOKE
espera_falha   "hospedado: chave pública errada" env SITE_URL=http://127.0.0.1:$PORTA_APP SUPABASE_URL=$HOSPEDADO SUPABASE_ANON_KEY=chave-errada bash $SMOKE
espera_sucesso "ambiente local saudável"    env SITE_URL=http://127.0.0.1:$PORTA_APP SUPABASE_URL=$LOCAL SUPABASE_ANON_KEY=$CHAVE bash $SMOKE
grep -q "FUMACA OK" /tmp/smoke_saida.txt && ok "imprime FUMACA OK" || erro "imprime FUMACA OK"

echo "falhas: $falhas"
exit $((falhas > 0))
