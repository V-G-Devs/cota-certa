#!/usr/bin/env bash
# Integração real da massa de carga (F17.8, PGX-374): somente Supabase LOCAL descartável.
# Reset antes e depois. Seed de produção com o concurso FICTÍCIO 9999, guarda de ensaio,
# preparar_carga.sql com 5 bolões x 10 cotas e fecha_em no próximo minuto cheio, fechamento real
# pelo job e modo verificar (fechados no prazo e venda dupla vazia).
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ ${COTA_F17_LOCAL:-} == 1 ]] || { echo 'Defina COTA_F17_LOCAL=1: este teste reseta o Supabase local.' >&2; exit 2; }
for c in psql supabase; do
  command -v "$c" >/dev/null || { echo "FALHA: $c indisponivel" >&2; exit 2; }
done
DB='host=127.0.0.1 port=54322 dbname=postgres user=postgres'
unset PGSERVICE PGHOST PGHOSTADDR PGPORT PGDATABASE PGUSER CARGA_SENHA
raiz_sql=$PWD
# Caminhos dentro de \ir não passam pela conversão de argumentos do Git Bash.
if command -v cygpath >/dev/null; then raiz_sql=$(cygpath -m "$PWD"); fi
# Autenticação via pgpass/PGPASSFILE ou PGPASSWORD do banco local; nunca imprima credenciais.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
supabase db reset --yes
limpar() {
  local resultado=$?
  trap - EXIT
  if ! supabase db reset --yes; then
    echo 'FALHA: reset final; remova a massa de carga antes de reutilizar o banco' >&2
    resultado=1
  fi
  rm -rf "$tmp"
  exit "$resultado"
}
trap limpar EXIT
psql_local() { psql -X -w "$DB" -v ON_ERROR_STOP=1 "$@"; }
contar() { psql_local -At -c "$1" | tr -d '\r'; }
falha() {
  local esperado=$1; shift
  if "$@" >"$tmp/saida" 2>&1; then
    cat "$tmp/saida"; echo "FALHA: aceitou $esperado"; exit 1
  fi
  grep -F "$esperado" "$tmp/saida" >/dev/null || { cat "$tmp/saida"; exit 1; }
  echo "OK: rejeitou $esperado"
}

# 9999 é EXCLUSIVAMENTE fixture local, nunca uma confirmação da CAIXA.
psql_local -q -v numero_concurso=9999 -v sorteio_previsto_em=2027-01-01T20:00:00-03:00 \
  -v origem_calendario='TESTE LOCAL F17; NAO OFICIAL' -f supabase/seed_producao.sql >/dev/null

# Próximo minuto cheio com folga para preparar (>= 75 s à frente).
fecha_em=$(contar "select to_char(date_trunc('minute', now() + interval '135 seconds') at time zone 'UTC', 'YYYY-MM-DD\"T\"HH24:MI:SS\"Z\"')")
carga() { psql_local -v boloes=5 -v cotas=10 -v fecha_em="$fecha_em" "$@" -f carga/preparar_carga.sql; }

# Guarda: nada é escrito sem o marcador explícito e a identidade do banco.
falha 'carga_guarda: informe -v confirmo_ensaio=sim' carga -v ref_ensaio=local
falha 'carga_guarda: informe -v ref_ensaio' carga -v confirmo_ensaio=sim
falha 'nao pertence ao ensaio' carga -v confirmo_ensaio=sim -v ref_ensaio=abcdefghijklmnopqrst
mutacao() {
  local esperado=$1 sql=$2
  # A guarda roda antes de qualquer COMMIT; o rollback desfaz a mutação.
  printf "begin;\n%s\n\\\\set confirmo_ensaio sim\n\\\\set ref_ensaio local\n\\\\ir '%s/carga/preparar_carga.sql'\nrollback;\n" \
    "$sql" "$raiz_sql" >"$tmp/caso.sql"
  falha "$esperado" psql_local -f "$tmp/caso.sql"
}
mutacao 'concurso de numero real' "update public.concurso set numero = 2950 where nome = 'Mega da Virada 2026';"
mutacao 'nao e local' "select vault.create_secret('https://abcdefghijklmnopqrst.supabase.co/functions/v1', 'url_funcoes');"
# Ref digitado bate com o Vault, mas o banco não declara ser o ensaio (ex.: ref da produção colado
# por engano): sem o marcador ambiente=ensaio, recusa.
mutacao_ref() {
  local esperado=$1 sql=$2
  printf "begin;\n%s\n\\\\set confirmo_ensaio sim\n\\\\set ref_ensaio abcdefghijklmnopqrst\n\\\\ir '%s/carga/preparar_carga.sql'\nrollback;\n" \
    "$sql" "$raiz_sql" >"$tmp/caso.sql"
  falha "$esperado" psql_local -f "$tmp/caso.sql"
}
mutacao_ref 'sem o marcador ambiente=ensaio' "select vault.create_secret('https://abcdefghijklmnopqrst.supabase.co/functions/v1', 'url_funcoes');"
mutacao_ref 'sem o marcador ambiente=ensaio' "select vault.create_secret('https://abcdefghijklmnopqrst.supabase.co/functions/v1', 'url_funcoes'); select vault.create_secret('producao', 'ambiente');"
[[ $(contar "select count(*) from auth.users where phone like '55009%'") == 0 ]] \
  || { echo 'FALHA: guarda deixou usuarios de carga'; exit 1; }

# Com -e (eco das consultas), a senha não pode sair na tela nem no texto da consulta (pg_stat_activity).
carga -e -v confirmo_ensaio=sim -v ref_ensaio=local -v senha_carga=SenhaK6Fixture91 -v manifesto="$tmp/manifesto.json" | tee "$tmp/preparo"
if grep -q 'SenhaK6Fixture91' "$tmp/preparo"; then echo 'FALHA: senha da carga ecoada na consulta'; exit 1; fi
[[ $(contar "select count(*) from auth.users where phone like '55009%' and encrypted_password = extensions.crypt('SenhaK6Fixture91', encrypted_password)") -gt 0 ]]   || { echo 'FALHA: senha da carga nao gravada'; exit 1; }
grep -q "^CARGA PREPARADA 5 boloes x 10 cotas, fecha_em " "$tmp/preparo"

linha=$(contar "select count(*), count(distinct b.fecha_em), min(b.total_cotas), max(b.total_cotas),
  bool_and(b.estado = 'aberto'), sum((select count(*) from public.cota c where c.bolao_id = b.id)),
  sum((select count(*) from public.cota c where c.bolao_id = b.id and c.estado = 'paga'))
  from public.bolao b join public.perfil p on p.id = b.organizador_id join auth.users u on u.id = p.auth_id
  where u.phone like '550091%'")
[[ $linha == '5|1|10|10|t|50|20' ]] || { echo "FALHA: massa inesperada: $linha"; exit 1; }
[[ $(contar "select count(*) from auth.users where phone like '550092%'") == 20 ]] \
  || { echo 'FALHA: participantes de carga'; exit 1; }
# Manifesto sem segredo: 5 bolões com código e o mesmo fecha_em.
node -e '
  const m = JSON.parse(require("node:fs").readFileSync(process.argv[1], "utf8"));
  if (m.boloes.length !== 5 || m.cotas !== 10 || m.reservas_previas !== 2 || m.participantes !== 20) process.exit(1);
  if (!m.boloes.every((b) => /^CARGA[A-Z0-9]{4}$/.test(b.codigo))) process.exit(1);
  if (Date.parse(m.fecha_em) !== Date.parse(process.argv[2])) process.exit(1);
' "$tmp/manifesto.json" "$fecha_em" || { cat "$tmp/manifesto.json"; echo 'FALHA: manifesto'; exit 1; }
if grep -Eiq 'senha|token|eyJ' "$tmp/manifesto.json"; then echo 'FALHA: manifesto com segredo'; exit 1; fi

# Antes do horário: nenhum fechado; exigir_fechados recusa.
carga -v confirmo_ensaio=sim -v ref_ensaio=local -v modo=verificar 2>&1 | tee "$tmp/verif1"
grep -q '0 de 5 fechados ate ' "$tmp/verif1"
grep -q 'venda dupla: nenhuma' "$tmp/verif1"
falha 'carga_fechamento_atrasado' carga -v confirmo_ensaio=sim -v ref_ensaio=local -v modo=verificar -v exigir_fechados=sim

# Fechamento real: espera o horário e roda o mesmo corpo do job fechar_boloes.
alvo=$(node -e 'console.log(Math.ceil((Date.parse(process.argv[1]) - Date.now()) / 1000) + 2)' "$fecha_em")
if (( alvo > 0 )); then echo "aguardando ${alvo}s ate fecha_em"; sleep "$alvo"; fi
psql_local -q -c 'select interno.fechar_vencidos()' >/dev/null
carga -v confirmo_ensaio=sim -v ref_ensaio=local -v modo=verificar -v exigir_fechados=sim 2>&1 | tee "$tmp/verif2"
grep -q '5 de 5 fechados ate ' "$tmp/verif2"
grep -q '^VERIFICACAO CARGA OK$' "$tmp/verif2"
# Local não tem url_funcoes/token_servico no Vault: o fechamento não pede a montagem e não há
# candidata. No ensaio, exigir_candidata=sim é o que prova "fechado com candidata até F+5".
grep -q '0 de 5 com candidata ate ' "$tmp/verif2"
falha 'carga_candidata_ausente: 0 de 5' carga -v confirmo_ensaio=sim -v ref_ensaio=local -v modo=verificar -v exigir_candidata=sim
echo 'CARGA INTEGRACAO OK'
