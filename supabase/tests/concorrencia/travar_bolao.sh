#!/usr/bin/env bash
# F02.7 — verificação de concorrência de public.travar_bolao contra o banco local.
# Sessão A trava o bolão e segura 3 s; sessão B, com lock_timeout de 500 ms, tem de terminar com
# "canceling statement due to lock timeout". Cria e apaga os dados de teste.
# Uso: bash supabase/tests/concorrencia/travar_bolao.sh
set -euo pipefail
CONTAINER="${CONTAINER:-supabase_db_cota-certa}"
FONE=+5569999998802

psql_pg() { docker exec -i "$CONTAINER" psql -X -q -At -v ON_ERROR_STOP=1 -U postgres -d postgres "$@"; }

limpar() {
  docker exec -i "$CONTAINER" psql -X -q -U postgres -d postgres >/dev/null 2>&1 <<SQL || true
delete from public.bolao_papel where bolao_id in (select b.id from public.bolao b join public.perfil p on p.id = b.organizador_id join auth.users u on u.id = p.auth_id where u.phone = '$FONE');
delete from public.bolao where organizador_id in (select p.id from public.perfil p join auth.users u on u.id = p.auth_id where u.phone = '$FONE');
delete from public.perfil where auth_id in (select id from auth.users where phone = '$FONE');
delete from auth.users where phone = '$FONE';
SQL
}
trap limpar EXIT
limpar

ID=$(psql_pg <<SQL | tail -1
with u as (
  insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at)
  values (gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$FONE', now(), now(), now())
  returning id
), p as (insert into public.perfil (auth_id, nome) select id, 'Teste Trava' from u returning id)
insert into public.bolao (organizador_id, concurso_id, nome)
select p.id, (select id from public.concurso where modalidade = 'megasena' and numero = 0), 'Bolão trava' from p
returning id;
SQL
)
echo "bolão de teste: $ID"

# sessão A em segundo plano
psql_pg -c "begin; select public.travar_bolao('$ID'); select pg_sleep(3); commit;" >/dev/null &
A=$!
sleep 1

saida=$(psql_pg -c "set lock_timeout = '500ms'; select public.travar_bolao('$ID');" 2>&1 || true)
wait $A
echo "sessão B: $saida"
if grep -q "canceling statement due to lock timeout" <<<"$saida"; then
  echo "travar_bolao: ok (sessão B esperou a trava e caiu no lock timeout)"
else
  echo "travar_bolao: FALHOU"; exit 1
fi
