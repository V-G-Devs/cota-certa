#!/usr/bin/env bash
# Portão verde do Cota Certa: banco, domínio e app. Para no primeiro vermelho.
# Uso: scripts/portao-verde.sh [--sem-banco]
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/bin/supabase-dl:$HOME/AppData/Local/Microsoft/WinGet/Links:/d/flutter/bin:$PATH"
export NO_COLOR=1

if [[ "${1:-}" != "--sem-banco" ]]; then
  echo "== banco"
  supabase db reset >/dev/null
  supabase test db 2>&1 | grep -v -E "^(Try the new|To switch|Steps and|Coding agents)" | tail -4
  bash supabase/tests/sessao/equipe_login.sh | tail -1
  bash supabase/tests/sessao/F15_equipe_login.sh | tail -1
  bash supabase/tests/concorrencia/travar_bolao.sh | tail -1
else
  echo "== banco: pulado (--sem-banco)"
fi

echo "== dominio"
deno fmt --check
deno lint
deno test supabase/functions/_shared/dominio 2>&1 | grep -E "passed|failed"

echo "== app"
(cd app && flutter analyze | tail -1 && flutter test | tail -1)

echo "PORTAO VERDE"
