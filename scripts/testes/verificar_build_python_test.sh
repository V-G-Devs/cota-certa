#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf '#!/bin/sh\nexit 49\n' > "$tmp/python3"
chmod +x "$tmp/python3"
export PYTHON_QUEBRADO="$tmp/python3"
# Isola a descoberta do interpretador sem depender do PATH da maquina.
command() {
  if [[ ${1:-} == -v && ( ${2:-} == python3 || ${2:-} == python ) ]]; then
    if [[ ${QUEBRADO:-} == sim && ${2:-} == python3 ]]; then
      printf '%s\n' "$PYTHON_QUEBRADO"
      return
    fi
    [[ ${2:-} == "${DISPONIVEL:-}" ]] || return 1
    printf '/bin/echo\n'
    return
  fi
  builtin command "$@"
}
export -f command
for DISPONIVEL in python3 python; do
  export DISPONIVEL
  saida=$(bash scripts/lancamento/verificar_build.sh fixture)
  [[ $saida == *'verificar_build.py fixture' ]] || { echo 'FALHA selecao Python'; exit 1; }
done
export QUEBRADO=sim DISPONIVEL=python
status=0
saida=$(bash scripts/lancamento/verificar_build.sh fixture 2>&1) || status=$?
[[ $status == 0 && $saida == *'verificar_build.py fixture' ]] || {
  echo "FALHA fallback de Python quebrado: codigo $status"; exit 1;
}
export DISPONIVEL=nenhum
status=0
saida=$(bash scripts/lancamento/verificar_build.sh fixture 2>&1) || status=$?
[[ $status == 2 && $saida == *'FALHA: Python 3 indisponivel'* ]] || { echo 'FALHA diagnostico Python ausente'; exit 1; }
echo 'PYTHON BUILD OK'
