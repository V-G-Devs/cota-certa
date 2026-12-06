#!/usr/bin/env bash
# Integração do preparo do ensaio geral (F17.10, PGX-379): somente Supabase LOCAL descartável.
# Reset antes e depois. Guarda de ensaio; concurso fictício 9999 com sorteio em D+1 20:00;
# arquivo dos operadores; proposta pelo operador A e publicação pelo operador B (duas pessoas,
# a mudança de prazos é sensível); configuração vigente com conciliação de 30 min, selo em
# 60 min e a agenda de 30/12-31/12 deslocada para D e D+1. Rodar de novo não duplica o concurso.
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ ${COTA_F17_LOCAL:-} == 1 ]] || { echo 'Defina COTA_F17_LOCAL=1: este teste reseta o Supabase local.' >&2; exit 2; }
for c in psql supabase; do
  command -v "$c" >/dev/null || { echo "FALHA: $c indisponivel" >&2; exit 2; }
done
DB='host=127.0.0.1 port=54322 dbname=postgres user=postgres'
unset PGSERVICE PGHOST PGHOSTADDR PGPORT PGDATABASE PGUSER
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
supabase db reset --yes
limpar() {
  local resultado=$?
  trap - EXIT
  if ! supabase db reset --yes; then
    echo 'FALHA: reset final; remova o concurso de ensaio antes de reutilizar o banco' >&2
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
saida=$tmp/operadores.sql
if command -v cygpath >/dev/null; then saida=$(cygpath -m "$saida"); fi
dia=$(contar "select to_char((now() at time zone 'America/Sao_Paulo')::date + 1, 'YYYY-MM-DD')")
ensaio() { psql_local -v dia="$dia" -v saida="$saida" "$@" -f carga/preparar_ensaio.sql; }

falha 'carga_guarda: informe -v confirmo_ensaio=sim' ensaio -v ref_ensaio=local
falha 'carga_guarda: informe -v ref_ensaio' ensaio -v confirmo_ensaio=sim
falha 'informe -v saida' psql_local -v confirmo_ensaio=sim -v ref_ensaio=local -v dia="$dia" -f carga/preparar_ensaio.sql
falha 'carga_parametro: dia' psql_local -v confirmo_ensaio=sim -v ref_ensaio=local -v dia=ontem -v saida="$saida" -f carga/preparar_ensaio.sql
[[ $(contar "select count(*) from public.concurso where numero = 9999") == 0 ]] \
  || { echo 'FALHA: guarda deixou concurso de ensaio'; exit 1; }

# Modo ref: marcador ambiente=ensaio no Vault é obrigatório; o arquivo gerado só roda numa
# conexão cujo host ou usuário contém o ref (direta db.<ref>.supabase.co ou pooler usuario.<ref>).
saida_ref=$tmp/operadores_ref.sql
if command -v cygpath >/dev/null; then saida_ref=$(cygpath -m "$saida_ref"); fi
raiz_sql=$PWD
if command -v cygpath >/dev/null; then raiz_sql=$(cygpath -m "$PWD"); fi
caso_ref() {
  printf "begin;\n%s\n\\\\set confirmo_ensaio sim\n\\\\set ref_ensaio abcdefghijklmnopqrst\n\\\\set dia %s\n\\\\set saida '%s'\n\\\\ir '%s/carga/preparar_ensaio.sql'\nrollback;\n" \
    "$1" "$dia" "$saida_ref" "$raiz_sql" >"$tmp/caso.sql"
  echo "$tmp/caso.sql"
}
url_ref="select vault.create_secret('https://abcdefghijklmnopqrst.supabase.co/functions/v1', 'url_funcoes');"
falha 'sem o marcador ambiente=ensaio' psql_local -f "$(caso_ref "$url_ref")"
psql_local -f "$(caso_ref "$url_ref select vault.create_secret('ensaio', 'ambiente');")" | grep -q '^ENSAIO PREPARADO' \
  || { echo 'FALHA: guarda com marcador nao preparou'; exit 1; }
falha 'arquivo do ensaio abcdefghijklmnopqrst' psql_local -f "$saida_ref"
[[ $(contar "select count(*) from public.config_proposta") == 0 ]] || { echo 'FALHA: proposta fora do ensaio'; exit 1; }

ensaio -v confirmo_ensaio=sim -v ref_ensaio=local | tee "$tmp/preparo"
grep -q '^ENSAIO PREPARADO concurso 9999' "$tmp/preparo"
ensaio -v confirmo_ensaio=sim -v ref_ensaio=local >/dev/null
linha=$(contar "select count(*), min(status), min(to_char(sorteio_previsto_em at time zone 'America/Sao_Paulo', 'YYYY-MM-DD HH24:MI')),
  min(to_char(encerra_apostas_em at time zone 'America/Sao_Paulo', 'YYYY-MM-DD HH24:MI')), bool_and(origem_calendario like 'ENSAIO GERAL%')
  from public.concurso where modalidade = 'megasena' and numero = 9999")
amanha=$(contar "select to_char('$dia'::date + 1, 'YYYY-MM-DD')")
[[ $linha == "1|aberto|$amanha 20:00|$amanha 17:00|t" ]] || { echo "FALHA: concurso inesperado: $linha"; exit 1; }
grep -q "propor_configuracao('megasena'," "$saida" || { cat "$saida"; echo 'FALHA: arquivo dos operadores'; exit 1; }
if grep -Eiq 'senha|password|eyJ' "$saida"; then echo 'FALHA: arquivo dos operadores com segredo'; exit 1; fi

# Dois operadores: postgres faz o papel de A e depois de B (troca de db_role, como no teste da F15).
psql_local -q <<'SQL'
grant cota_equipe to postgres with inherit true;
insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000e0a01', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '5500930000001', now(), '{}', '{}', now(), now()),
       ('00000000-0000-4000-8000-0000000e0a02', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '5500930000002', now(), '{}', '{}', now(), now());
insert into public.equipe_papel (perfil_id, papel, db_role, motivo)
select p.id, 'configuracao', case u.phone when '5500930000001' then session_user::text else 'eq_ensaio_b' end, 'teste ensaio'
  from public.perfil p join auth.users u on u.id = p.auth_id where u.phone in ('5500930000001', '5500930000002');
SQL
psql_local -f "$saida" | tee "$tmp/propor"
proposta=$(grep -oE "publicar_configuracao\('[0-9a-f-]{36}'" "$tmp/propor" | grep -oE '[0-9a-f-]{36}')
[[ -n $proposta ]] || { echo 'FALHA: proposta sem id'; exit 1; }
falha 'revisao_exige_outro_operador' psql_local -c "select public.publicar_configuracao('$proposta', 'Conferido: ensaio geral')"
psql_local -q -c "update public.equipe_papel set db_role = 'eq_ensaio_a' where db_role = session_user::text;
  update public.equipe_papel set db_role = session_user::text where db_role = 'eq_ensaio_b';"
psql_local -q -c "select public.publicar_configuracao('$proposta', 'Conferido: ensaio geral')" >/dev/null
cfg=$(contar "select c.versao, c.politicas_prazo ->> 'conciliacao_duracao', c.politicas_prazo ->> 'selo_apos_fechamento',
  to_char((c.politicas_prazo ->> 'fechamento_padrao')::timestamptz at time zone 'America/Sao_Paulo', 'YYYY-MM-DD HH24:MI'),
  to_char((c.politicas_prazo ->> 'limite_registro')::timestamptz at time zone 'America/Sao_Paulo', 'YYYY-MM-DD HH24:MI')
  from public.config_loteria c where c.modalidade = 'megasena' order by c.versao desc limit 1")
[[ $cfg == "2|00:30:00|01:00:00|$dia 18:00|$amanha 17:00" ]] || { echo "FALHA: configuracao inesperada: $cfg"; exit 1; }
echo 'ENSAIO INTEGRACAO OK'
