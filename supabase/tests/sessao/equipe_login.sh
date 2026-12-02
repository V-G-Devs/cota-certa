#!/usr/bin/env bash
# F02.7 — caminho SQL da equipe com login próprio (session_user = login da equipe).
# O pgTAP roda como `postgres`, que no Supabase não é superusuário e não pode
# `set session authorization`; por isso este trecho conecta de verdade com um login de teste.
# Roda contra o banco local (container do `supabase start`). Sem senha: a conexão local do
# container é `trust`. Cria e apaga o login e as linhas de teste.
# Uso: bash supabase/tests/sessao/equipe_login.sh
set -euo pipefail
CONTAINER="${CONTAINER:-supabase_db_cota-certa}"
LOGIN=eq_login_f02_teste
FONE=+5569999998801

psql_como() { docker exec -i "$CONTAINER" psql -X -q -At -v ON_ERROR_STOP=1 -h 127.0.0.1 -U "$1" -d postgres; }

limpar() {
  docker exec -i "$CONTAINER" psql -X -q -U postgres -d postgres >/dev/null 2>&1 <<SQL || true
delete from public.equipe_papel where db_role = '$LOGIN';
delete from public.perfil where auth_id in (select id from auth.users where phone = '$FONE');
delete from auth.users where phone = '$FONE';
drop role if exists $LOGIN;
SQL
}
trap limpar EXIT
limpar

psql_como postgres >/dev/null <<SQL
create role $LOGIN login in role cota_equipe;
with u as (
  insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at)
  values (gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$FONE', now(), now(), now())
  returning id
), p as (insert into public.perfil (auth_id, nome) select id, 'Equipe Teste' from u returning id)
insert into public.equipe_papel (perfil_id, papel, db_role, motivo) select id, 'resultado', '$LOGIN', 'teste equipe_login.sh' from p;
SQL

falhas=0
confere() { # descrição, esperado, obtido
  if [[ "$2" == "$3" ]]; then echo "ok - $1"; else echo "not ok - $1 (esperado '$2', obtido '$3')"; falhas=$((falhas + 1)); fi
}

confere "session_user é o login da equipe" "$LOGIN" "$(echo "select session_user;" | psql_como $LOGIN)"
confere "eh_equipe() verdadeiro com papel vigente" "t" "$(echo "select interno.eh_equipe();" | psql_como $LOGIN)"
confere "exigir_papel_equipe('resultado') passa" "passou" "$(echo "select interno.exigir_papel_equipe('resultado'); select 'passou';" | psql_como $LOGIN | tail -1)"
saida=$(echo "select interno.exigir_papel_equipe('triagem');" | psql_como $LOGIN 2>&1 || true)
confere "exigir_papel_equipe('triagem') sem o papel → sem_permissao" "1" "$(grep -c 'ERROR:  sem_permissao' <<<"$saida")"
saida=$(echo "select interno.exigir_papel_equipe(gen_random_uuid(), 'resultado');" | psql_como $LOGIN 2>&1 || true)
confere "login da equipe não usa o caminho do painel" "1" "$(grep -c 'ERROR:  permission denied' <<<"$saida")"
saida=$(echo "select id from public.equipe_papel;" | psql_como $LOGIN 2>&1 || true)
confere "login da equipe não lê equipe_papel direto" "1" "$(grep -c 'ERROR:  permission denied' <<<"$saida")"

echo "update public.equipe_papel set ativo = false, revogado_em = now() where db_role = '$LOGIN';" | psql_como postgres >/dev/null
confere "eh_equipe() falso depois de revogar" "f" "$(echo "select interno.eh_equipe();" | psql_como $LOGIN)"
saida=$(echo "select interno.exigir_papel_equipe('resultado');" | psql_como $LOGIN 2>&1 || true)
confere "papel revogado → sem_permissao" "1" "$(grep -c 'ERROR:  sem_permissao' <<<"$saida")"

if [[ $falhas -gt 0 ]]; then echo "FALHOU: $falhas"; exit 1; fi
echo "equipe_login: tudo certo"
