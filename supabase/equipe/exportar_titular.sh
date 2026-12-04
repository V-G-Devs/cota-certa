#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077

if [[ $# != 2 || ! $1 =~ ^OC-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$ ||
      ! $2 =~ ^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$ ]]; then
  printf 'Uso: %s <protocolo> <perfil_id>\n' "$0" >&2
  exit 2
fi
: "${PGSERVICE:?Defina PGSERVICE para a conexão da equipe.}"
zip_bin="${SEVEN_ZIP:-7z}"
for ferramenta in psql openssl "$zip_bin"; do
  if ! command -v "$ferramenta" >/dev/null; then
    printf 'Ferramenta indisponível: %s\n' "$ferramenta" >&2
    exit 1
  fi
done

repositorio=$(cd "$(dirname "$0")/../.." && pwd -P)
destino=$(cd "${COTA_EXPORT_DIR:-${TMPDIR:-/tmp}}" && pwd -P)
case "$destino/" in
  "$repositorio/"*) printf 'Escolha um diretório privado fora do repositório.\n' >&2; exit 2 ;;
esac
pacote=$(mktemp -d "$destino/cota-export.XXXXXXXX")
sucesso=false
limpar() {
  rm -f -- "$pacote/titular.json"
  if [[ $sucesso == false ]]; then
    rm -f -- "$pacote/export-$1.zip"
    rmdir -- "$pacote"
  fi
}
trap 'limpar "$1"' EXIT

# A substituição :'variavel' do psql envia cada argumento como literal SQL.
printf '%s\n' "select jsonb_pretty(interno.exportar_dados_titular(:'protocolo', :'perfil_id'::uuid));" |
  psql -X -qAt -v ON_ERROR_STOP=1 -v "protocolo=$1" -v "perfil_id=$2" -f - > "$pacote/titular.json"
senha=$(openssl rand -hex 24)
(
  cd "$pacote"
  "$zip_bin" a -tzip -mem=AES256 "-p$senha" "export-$1.zip" titular.json >/dev/null
)
sucesso=true
printf 'Arquivo %s/export-%s.zip\nSenha %s\n' "$pacote" "$1" "$senha"
