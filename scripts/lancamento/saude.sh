#!/usr/bin/env bash
# Painel de saúde da operação (F17.7): imprime interno.saude_operacao() legível. Somente leitura.
# Uso: saude.sh [service-do-pg_service.conf]   (sem argumento: Supabase local 127.0.0.1:54322)
# Senha nunca aqui: ~/.pgpass/PGPASSFILE (ou PGPASSWORD só no banco local). Sai 1 se ok = false.
set -euo pipefail
falhar() { printf '%s\n' "$1" >&2; exit "${2:-2}"; }
[[ $# -le 1 ]] || falhar 'Uso: saude.sh [service-do-pg_service.conf]'
psql_bin=${PSQL_BIN:-psql}
if [[ $# == 1 ]]; then
  [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]] || falhar 'FALHA service inválido'
  # Só o service escolhido: nada herdado do ambiente aponta para outro banco.
  unset PGHOST PGHOSTADDR PGPORT PGDATABASE PGUSER
  export PGSERVICE="$1"
  alvo=$1
else
  unset PGSERVICE
  export PGHOST=127.0.0.1 PGPORT=54322 PGDATABASE=postgres PGUSER=postgres
  alvo='local'
fi
export PGCONNECT_TIMEOUT=10
# Uma linha por campo: nome<TAB>valor. Objetos (jobs) saem como "job=n, ..."; vazio sai 0.
consulta="with s as (select interno.saude_operacao() as j)
select e.key, case pg_catalog.jsonb_typeof(e.value)
  when 'object' then coalesce((select pg_catalog.string_agg(x.k || '=' || coalesce(x.v, 'nunca'), ', ' order by x.k)
                                 from pg_catalog.jsonb_each_text(e.value) x(k, v)), '0')
  else e.value #>> '{}' end
from s, pg_catalog.jsonb_each(s.j) e
order by e.key = 'ok', e.key;"
erro=$(mktemp)
trap 'rm -f "$erro"' EXIT
if ! saida=$("$psql_bin" -X -w -A -t -F $'\t' -v ON_ERROR_STOP=1 -c "$consulta" 2>"$erro"); then
  # Só a primeira linha com ERROR/FATAL (código e mensagem do servidor), curta; DETAIL/CONTEXT ficam de fora.
  motivo=$(grep -m1 -E 'ERROR|FATAL|error:' "$erro" | tr -d '\r' | cut -c1-200 || true)
  falhar "FALHA consulta de interno.saude_operacao() ($alvo)${motivo:+: $motivo}"
fi
saida=${saida//$'\r'/}
ok=
printf 'Saúde da operação (%s)\n' "$alvo"
while IFS=$'\t' read -r campo valor; do
  [[ -n "$campo" ]] || continue
  if [[ "$campo" == ok ]]; then ok=$valor; continue; fi
  marca='  '
  [[ "$valor" == 0 ]] || marca='!!'
  printf '%s %-30s %s\n' "$marca" "$campo" "$valor"
done <<<"$saida"
case "$ok" in
  t|true) echo 'SAUDE OK' ;;
  f|false) echo 'SAUDE COM PROBLEMAS'; exit 1 ;;
  *) falhar 'FALHA resposta sem o campo ok' ;;
esac
