#!/usr/bin/env bash
# Portão verde do Cota Certa: banco, domínio e app. Para no primeiro vermelho.
# Uso: scripts/portao-verde.sh [--sem-banco]
# F17 bootstrap roda a parte (reseta o banco e usa calendario ficticio):
# COTA_F17_LOCAL=1 bash scripts/testes/lancamento_fumaca_test.sh
# COTA_F17_LOCAL=1 bash scripts/testes/backup_integracao_test.sh
# COTA_F17_LOCAL=1 bash scripts/testes/carga_integracao_test.sh
# COTA_F17_LOCAL=1 bash scripts/testes/ensaio_integracao_test.sh
# COTA_F17_LOCAL=1 bash scripts/testes/portao_integracao_test.sh
# COTA_F17_LOCAL=1 bash scripts/testes/preparar_local_test.sh
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/bin:$HOME/.local/bin/supabase-dl:$HOME/AppData/Local/Microsoft/WinGet/Links:${FLUTTER_BIN:-/c/flutter/bin:/d/flutter/bin}:$PATH"
export NO_COLOR=1

if [[ "${1:-}" != "--sem-banco" ]]; then
  echo "== banco"
  command -v supabase >/dev/null || { echo 'FALHA: supabase indisponivel' >&2; exit 2; }
  supabase db reset >/dev/null
  supabase db lint --level error --fail-on error
  supabase test db 2>&1 | grep -v -E "^(Try the new|To switch|Steps and|Coding agents)" | tail -4
  bash supabase/tests/sessao/equipe_login.sh | tail -1
  bash supabase/tests/sessao/F15_equipe_login.sh | tail -1
  bash supabase/tests/sessao/F11_equipe_resultado.sh | tail -1
  bash supabase/tests/concorrencia/travar_bolao.sh | tail -1
  bash supabase/tests/concorrencia/F05_ultima_cota.sh | tail -1
  bash supabase/tests/concorrencia/F06_confirmacao_dupla.sh | tail -1
  bash supabase/tests/concorrencia/F08_selo_concorrente.sh | tail -1
  bash supabase/tests/concorrencia/F09_registro_concorrente.sh | tail -1
  # F03/F04: login, conta e criar/publicar com as Edges contra o stack local (precisa do stack completo no ar)
  SUPABASE_ANON_KEY=$(supabase status -o env 2>/dev/null | sed -n 's/^PUBLISHABLE_KEY="\(.*\)"$/\1/p') \
    deno test --allow-net --allow-env --allow-read supabase/tests/auth/ supabase/tests/edge/ 2>&1 | grep -E "passed|failed"
else
  echo "== banco: pulado (--sem-banco)"
fi

echo "== scripts F17 (sem rede)"
for teste in scripts/testes/teste_otp_test.sh scripts/testes/verificar_*_test.sh scripts/testes/f17_pre_requisitos_test.sh scripts/testes/saude_test.sh scripts/testes/backup_test.sh; do
  bash "$teste"
done
node scripts/testes/carga_test.mjs

echo "== dominio"
deno fmt --check
deno lint
deno test hospedagem/functions
bash scripts/testes/hospedagem_test.sh
deno test --allow-read --allow-net=deno.land supabase/functions/_shared/dominio supabase/functions/simular_jogos supabase/functions/gerar_pix_teste supabase/functions/obter_convite supabase/functions/gerar_previa_convite supabase/functions/gerar_pix_cota supabase/functions/processar_lista supabase/functions/gerar_folha_pdf supabase/functions/autorizar_upload supabase/functions/publicar_evidencia supabase/functions/carimbar_historico supabase/functions/limpar_orfaos supabase/functions/buscar_resultado supabase/functions/processar_resultado supabase/functions/processar_rateio supabase/functions/painel_resultado supabase/functions/painel_ocorrencias supabase/functions/verificar_cota supabase/functions/enviar_push_pendente supabase/functions/conectar_abacatepay supabase/functions/desconectar_abacatepay supabase/functions/webhook_cota supabase/functions/reconciliar_cobrancas supabase/functions/_shared/infra supabase/functions/_shared/ip_cliente_test.ts 2>&1 | grep -E "passed|failed"

echo "== app"
(cd app && flutter analyze | tail -1 && flutter test | tail -1)

echo "PORTAO VERDE"
