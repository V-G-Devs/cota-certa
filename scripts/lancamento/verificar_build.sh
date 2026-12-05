#!/usr/bin/env bash
set -euo pipefail
# Python 3 e biblioteca padrao; nunca imprime conteudo ou valor encontrado.
python_bin=
for candidato in python3 python; do
  if caminho=$(command -v "$candidato") &&
    "$caminho" -c 'import sys; sys.exit(sys.version_info[0] != 3)' >/dev/null 2>&1; then
    python_bin=$caminho
    break
  fi
done
if [[ -z $python_bin ]]; then
  echo 'FALHA: Python 3 indisponivel; instale python3 ou python (versao 3).' >&2
  exit 2
fi
exec "$python_bin" "$(dirname "$0")/verificar_build.py" "$@"
