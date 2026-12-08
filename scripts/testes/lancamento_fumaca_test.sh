#!/usr/bin/env bash
# Integração real: somente Supabase LOCAL descartável. Reset antes e depois.
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ ${COTA_F17_LOCAL:-} == 1 ]] || { echo 'Defina COTA_F17_LOCAL=1: este teste reseta o Supabase local.' >&2; exit 2; }
command -v psql >/dev/null || { echo 'FALHA: psql indisponivel' >&2; exit 2; }
command -v supabase >/dev/null || { echo 'FALHA: supabase indisponivel' >&2; exit 2; }
DB='host=127.0.0.1 port=54322 dbname=postgres user=postgres'
raiz_sql=$PWD
# Caminhos dentro de \ir não passam pela conversão de argumentos do Git Bash.
if command -v cygpath >/dev/null; then raiz_sql=$(cygpath -m "$PWD"); fi
# Autenticação via pgpass/PGPASSFILE fora do repositório; nunca imprima credenciais.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
supabase db reset --yes
limpar() {
  local resultado=$?
  trap - EXIT
  if ! supabase db reset --yes; then
    echo 'FALHA: reset final; remova o calendario ficticio antes de reutilizar o banco' >&2
    resultado=1
  fi
  rm -rf "$tmp"
  exit "$resultado"
}
trap limpar EXIT
psql_local() { psql -X "$DB" -v ON_ERROR_STOP=1 "$@"; }
falha() {
  local esperado=$1; shift
  if "$@" >"$tmp/saida" 2>&1; then
    echo "FALHA: aceitou $esperado"; exit 1
  fi
  grep -F "$esperado" "$tmp/saida" >/dev/null || { cat "$tmp/saida"; exit 1; }
  if grep -q 'FUMACA OK' "$tmp/saida"; then cat "$tmp/saida"; exit 1; fi
  echo "OK: rejeitou $esperado"
}
falha 'fumaca_concurso' psql_local -f scripts/lancamento/fumaca.sql
falha 'fumaca_contexto' psql_local -v contexto=outro -f scripts/lancamento/fumaca.sql
# PGX-400: a restauração confere só a estrutura; concurso 0 (sem seed de produção) não reprova.
psql_local -v contexto=restauracao -f scripts/lancamento/fumaca.sql | tee "$tmp/saida"
grep -q '^FUMACA ESTRUTURAL OK$' "$tmp/saida"
if grep -q '^FUMACA OK$' "$tmp/saida"; then echo 'FALHA: restauracao imprimiu FUMACA OK'; exit 1; fi
falha 'seed_calendario_pendente' psql_local -f supabase/seed_producao.sql
# PGX-407: o concurso 3100 é sorteado em 01/01/2027; 31/12 e outras datas são recusadas.
for data in 2026-12-31T20:00:00-03:00 2027-01-02T00:30:00-03:00 2027-01-01T20:00:00; do
  falha seed_calendario_invalido psql_local -v numero_concurso=9999 -v sorteio_previsto_em=$data \
    -v origem_calendario='TESTE LOCAL F17; NAO OFICIAL' -f supabase/seed_producao.sql
done
# 9999 é EXCLUSIVAMENTE fixture local, nunca uma confirmação da CAIXA.
seed() {
  psql_local -v numero_concurso=9999 -v sorteio_previsto_em=2027-01-01T20:00:00-03:00 \
    -v origem_calendario='TESTE LOCAL F17; NAO OFICIAL' -f supabase/seed_producao.sql
}
# A fumaça falha depois do UPDATE; o concurso deve continuar 0 em outra conexão.
psql_local -c "select cron.alter_job(jobid, active := false) from cron.job where jobname = 'fechar_boloes'"
falha fumaca_jobs seed
[[ $(psql_local -Atc "select numero from public.concurso where nome = 'Mega da Virada 2026'") == 0 ]]
psql_local -c "select cron.alter_job(jobid, active := true) from cron.job where jobname = 'fechar_boloes'"
seed
seed # reaplicação idêntica não duplica nem altera configuração publicada
falha seed_concurso_ja_configurado psql_local -v numero_concurso=9998 \
  -v sorteio_previsto_em=2027-01-01T20:00:00-03:00 \
  -v origem_calendario='TESTE LOCAL F17; NAO OFICIAL' -f supabase/seed_producao.sql
psql_local -f scripts/lancamento/fumaca.sql | tee "$tmp/saida"
grep -q '^FUMACA OK$' "$tmp/saida"

mutacao() {
  local esperado=$1 sql=$2
  # Cada falha fecha a conexão e desfaz a transação; nunca persiste a mutação.
  printf "begin;\n%s\n\\\\ir '%s/scripts/lancamento/fumaca.sql'\nrollback;\n" "$sql" "$raiz_sql" >"$tmp/caso.sql"
  falha "$esperado" psql_local -f "$tmp/caso.sql"
}
mutacao fumaca_concurso "update public.concurso set numero = 0;"
mutacao fumaca_concurso "update public.concurso set sorteio_previsto_em = '2026-12-31 20:00:00-03';"
mutacao fumaca_concurso "update public.concurso set sorteio_previsto_em = '2027-01-02 00:00:00-03';"
mutacao fumaca_prazos "update public.concurso set encerra_apostas_em = '2026-12-31 16:00:00-03';"
mutacao fumaca_rls 'alter table public.concurso disable row level security;'
mutacao fumaca_rls 'create table public.f17_sem_rls (id int) partition by range(id);'
mutacao fumaca_interno 'grant execute on function interno.recurso_ligado(uuid,text) to anon;'
mutacao fumaca_interno 'grant execute on function interno.recurso_ligado(uuid,text) to public;'
mutacao fumaca_jobs "select cron.alter_job(jobid, active := false) from cron.job where jobname = 'fechar_boloes';"
mutacao fumaca_jobs "select cron.unschedule('selar_no_limite');"
mutacao fumaca_jobs "select cron.unschedule('alerta_saude');"
mutacao fumaca_plano 'drop table public.compra;'
# A parte estrutural continua valendo na restauração.
mutacao_restauracao() { mutacao "$1" "\set contexto restauracao
$2"; }
mutacao_restauracao fumaca_rls 'alter table public.concurso disable row level security;'
mutacao_restauracao fumaca_interno 'grant execute on function interno.recurso_ligado(uuid,text) to anon;'
mutacao_restauracao fumaca_jobs "select cron.unschedule('selar_no_limite');"
# Alterações inválidas só no fixture, com trigger restaurado antes da fumaça.
config_mutacao() {
  mutacao "$1" "alter table public.config_loteria disable trigger user; $2; alter table public.config_loteria enable trigger user;"
}
config_mutacao fumaca_flags "update public.config_loteria set flags = jsonb_set(flags, '{passe_ligado}', 'true')"
config_mutacao fumaca_flags "update public.config_loteria set flags = jsonb_set(flags, '{abacatepay_beta}', 'true')"
# Na restauração, flag ligado e concurso 0 são dados do dump, não defeito de estrutura (PGX-400).
cat >"$tmp/caso.sql" <<SQL
begin;
\set contexto restauracao
alter table public.config_loteria disable trigger user;
update public.config_loteria set flags = jsonb_set(flags, '{passe_ligado}', 'true');
alter table public.config_loteria enable trigger user;
update public.concurso set numero = 0;
\ir '$raiz_sql/scripts/lancamento/fumaca.sql'
rollback;
SQL
psql_local -f "$tmp/caso.sql" | grep -q '^FUMACA ESTRUTURAL OK$' || { echo 'FALHA: restauracao reprovou flag ligado'; exit 1; }
# O portão sempre roda o modo lançamento, mesmo se alguém repassar contexto=restauracao.
falha 'fumaca_limites: teto_participantes' psql_local -v contexto=restauracao -v teto_participantes=70 -f scripts/lancamento/portao.sql
config_mutacao fumaca_prazos "update public.config_loteria set politicas_prazo = politicas_prazo - 'encerrar_sem_recebi_dias'"
config_mutacao fumaca_prazos "update public.config_loteria set politicas_prazo = jsonb_set(politicas_prazo, '{prazo_repasse_dias}', '6')"
config_mutacao fumaca_limites "update public.config_loteria set limites_canal = jsonb_set(limites_canal, '{amigos,total_cotas_max}', '50')"
config_mutacao fumaca_limites "update public.config_loteria set limites_canal = jsonb_set(limites_canal, '{amigos,participantes_max}', '100')"
psql_local -f scripts/lancamento/fumaca.sql
falha 'fumaca_limites: teto_participantes' psql_local -v teto_participantes=70 -f scripts/lancamento/fumaca.sql

# Configuração v2+ publicada pela F15 (dois operadores): teto de 100 participantes (L-53).
# postgres faz o papel de A e depois de B (troca de db_role, como no teste da F15).
psql_local -q <<'SQL'
grant cota_equipe to postgres with inherit true;
insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000f1701', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '5500931700001', now(), '{}', '{}', now(), now()),
       ('00000000-0000-4000-8000-0000000f1702', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '5500931700002', now(), '{}', '{}', now(), now());
insert into public.equipe_papel (perfil_id, papel, db_role, motivo)
select p.id, 'configuracao', case u.phone when '5500931700001' then session_user::text else 'eq_fumaca_b' end, 'teste fumaca v2'
  from public.perfil p join auth.users u on u.id = p.auth_id where u.phone in ('5500931700001', '5500931700002');
SQL
# limites_canal é substituído inteiro pela proposta (merge raso): parte da última versão.
publicar_v() {
  local base=$1 participantes=$2 desde=${3:-now()} proposta
  proposta=$(psql_local -At -c "select public.propor_configuracao('megasena', $base,
      jsonb_build_object('limites_canal', jsonb_set(c.limites_canal, '{amigos,participantes_max}', '$participantes')),
      $desde, 'teste fumaca v2')
    from public.config_loteria c where c.modalidade = 'megasena' and c.versao = $base" | tr -d '\r')
  psql_local -q -c "update public.equipe_papel set db_role = 'eq_fumaca_a' where db_role = session_user::text;
    update public.equipe_papel set db_role = session_user::text where db_role = 'eq_fumaca_b';"
  psql_local -q -c "select public.publicar_configuracao('$proposta', 'Conferido: teste fumaca v2')" >/dev/null
  psql_local -q -c "update public.equipe_papel set db_role = 'eq_fumaca_b' where db_role = session_user::text;
    update public.equipe_papel set db_role = session_user::text where db_role = 'eq_fumaca_a';"
}
publicar_v 1 100
[[ $(psql_local -Atc "select max(versao) from public.config_loteria") == 2 ]]
falha 'fumaca_limites: participantes_max' psql_local -f scripts/lancamento/fumaca.sql
psql_local -v teto_participantes=100 -f scripts/lancamento/fumaca.sql | tee "$tmp/saida"
grep -q '^FUMACA OK$' "$tmp/saida"
psql_local -v aceite_abacatepay=nao -v teto_participantes=100 -f scripts/lancamento/portao.sql | grep -q '^PORTAO ABERTO$' \
  || { echo 'FALHA: portao nao abriu com a v2'; exit 1; }
mutacao_v2() {
  mutacao "$1" "\\set teto_participantes 100
alter table public.config_loteria disable trigger user; $2; alter table public.config_loteria enable trigger user;"
}
mutacao_v2 fumaca_historico "alter table public.config_proposta disable trigger user; update public.config_proposta set estado = 'descartada' where estado = 'publicada'; alter table public.config_proposta enable trigger user"
mutacao_v2 fumaca_historico "update public.config_loteria set versao = 3 where versao = 2"
mutacao_v2 fumaca_prazos "update public.config_loteria set politicas_prazo = jsonb_set(politicas_prazo, '{limite_registro}', '\"2026-12-31T19:00:00Z\"') where versao = 2"
mutacao_v2 fumaca_flags "update public.config_loteria set flags = jsonb_set(flags, '{passe_ligado}', 'true') where versao = 2"
# Versão agendada (vigência futura) não passa sem ser a vigente: o portão confere o que vai valer.
publicar_v 2 50 "now() + interval '1 day'"
falha 'fumaca_config: versao agendada' psql_local -v teto_participantes=100 -f scripts/lancamento/fumaca.sql
supabase db reset --yes
trap 'rm -rf "$tmp"' EXIT
echo 'TESTES F17 OK'
