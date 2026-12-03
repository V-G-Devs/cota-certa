#!/usr/bin/env bash
# F05 Review Focus 1 — duas pessoas pegam a última cota ao mesmo tempo, contra o banco local.
# Bolão aberto de 10 cotas com 9 tomadas. Sessão A (Ana) reserva a última e segura a transação 2 s;
# sessão B (Bia) tenta no meio: espera a trava do bolão e recebe `cotas_esgotadas`. No fim, as 10
# cotas estão tomadas, sem cota duplicada. Cria os dados de teste e apaga tudo ao sair (a auditoria é
# imutável por trigger; a limpeza desliga os triggers só nesta sessão do postgres).
# Uso: bash supabase/tests/concorrencia/F05_ultima_cota.sh
set -euo pipefail
CONTAINER="${CONTAINER:-supabase_db_cota-certa}"
F_ORG=+5569999998811
F_ANA=+5569999998812
F_BIA=+5569999998813
FONES="'$F_ORG','$F_ANA','$F_BIA'"

psql_pg() { docker exec -i "$CONTAINER" psql -X -q -At -v ON_ERROR_STOP=1 -U postgres -d postgres "$@"; }

# Claims do JWT de um usuário e papel authenticated (como testes.entrar_como, mas na sessão inteira).
entrar() {
  cat <<SQL
select set_config('request.jwt.claims', json_build_object('sub', u.id, 'role', 'authenticated',
  'amr', json_build_array(json_build_object('method', 'otp', 'timestamp', extract(epoch from now())::bigint)))::text, false)
  from auth.users u where u.phone = '$1';
set role authenticated;
SQL
}

limpar() {
  docker exec -i "$CONTAINER" psql -X -q -U postgres -d postgres >/dev/null 2>&1 <<SQL || true
set session_replication_role = replica;
create temp table b_ as select b.id from public.bolao b join public.perfil p on p.id = b.organizador_id
  join auth.users u on u.id = p.auth_id where u.phone = '$F_ORG';
delete from public.verificacao_cota where cota_id in (select id from public.cota where bolao_id in (select id from b_));
delete from public.cota where bolao_id in (select id from b_);
delete from public.reserva where bolao_id in (select id from b_);
delete from public.aceite_combinado where participante_id in (select id from public.participante where bolao_id in (select id from b_));
delete from public.fila_entrada where bolao_id in (select id from b_);
delete from public.participante_privado where participante_id in (select id from public.participante where bolao_id in (select id from b_));
delete from public.participante where bolao_id in (select id from b_);
delete from public.notificacao where bolao_id in (select id from b_);
delete from public.evento_auditoria where bolao_id in (select id from b_);
delete from public.convite where bolao_id in (select id from b_);
delete from public.combinado_versao where bolao_id in (select id from b_);
delete from public.chave_pix_historico where bolao_id in (select id from b_);
delete from public.bolao_papel where bolao_id in (select id from b_);
delete from public.bolao where id in (select id from b_);
delete from public.comando_idempotente where ator_ref in (select p.id from public.perfil p join auth.users u on u.id = p.auth_id where u.phone in ($FONES));
delete from public.aceite_conta where perfil_id in (select p.id from public.perfil p join auth.users u on u.id = p.auth_id where u.phone in ($FONES));
delete from public.perfil where auth_id in (select id from auth.users where phone in ($FONES));
delete from auth.users where phone in ($FONES);
SQL
}
trap limpar EXIT
limpar

# Usuários com telefone verificado e termos aceitos; o organizador cria e publica o bolão.
COD=$(psql_pg <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at)
select gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', f, now(), now(), now()
  from unnest(array[$FONES]) f;
update public.perfil p set nome = 'Teste Corrida', nome_curto = 'Teste', verificado_em = now()
  from auth.users u where u.id = p.auth_id and u.phone in ($FONES);
insert into public.aceite_conta (perfil_id, documento_id, declarou_18, origem, hash_documento)
select p.id, d.id, true, 'web', d.hash
  from public.perfil p join auth.users u on u.id = p.auth_id
  cross join (select distinct on (dl.tipo) dl.* from public.documento_legal dl
               where dl.obrigatorio and dl.publicado_em <= now() order by dl.tipo, dl.versao desc) d
 where u.phone in ($FONES);
$(entrar "$F_ORG")
create temp table novo_ as select (public.criar_bolao('Bolão corrida', (public.listar_concursos_disponiveis()->0->>'id')::uuid,
  'floresta', 'corrida-' || gen_random_uuid()) ->> 'bolao_id')::uuid as id;
select public.editar_rascunho((select id from novo_), '{"chave_pix_tipo":"cpf","chave_pix":"529.982.247-25",
  "nome_recebedor":"Carlos A. Silva","cota_ct":2500,"total_cotas":10,"max_por_pessoa":4}') is not null;
select public.publicar_bolao((select id from novo_), 'corrida-pub-' || gen_random_uuid()) is not null;
reset role;
-- 9 das 10 cotas tomadas por um participante presencial de apoio
with pa as (insert into public.participante (bolao_id, nome_curto, status, origem)
            select id, 'Apoio C.', 'ativo', 'presencial' from novo_ returning id, bolao_id)
update public.cota c set estado = 'reservada', titular_id = pa.id from pa where c.bolao_id = pa.bolao_id and c.numero <= 9;
select c.codigo from public.convite c where c.bolao_id = (select id from novo_) and c.finalidade = 'participacao';
SQL
)
echo "convite de teste: $COD"

reservar() { # $1 telefone, $2 nome, $3 chave, $4 segundos segurando a transação
  psql_pg <<SQL 2>&1
$(entrar "$1")
begin;
select 'reserva ' || (public.reservar_cotas('$COD', 1, '$2', null, true, 1, '$3') ->> 'numeros');
select pg_sleep($4);
commit;
SQL
}

reservar "$F_ANA" "Ana Corrida" corrida-a 2 >"${TMPDIR:-/tmp}/f05_corrida_a.txt" &
A=$!
sleep 0.7
B_SAIDA=$(reservar "$F_BIA" "Bia Corrida" corrida-b 0 || true)
wait $A || true
A_SAIDA=$(cat "${TMPDIR:-/tmp}/f05_corrida_a.txt")
echo "sessão A: $A_SAIDA"
echo "sessão B: $B_SAIDA"

TOMADAS=$(psql_pg -c "select count(*) from public.cota c join public.convite v on v.bolao_id = c.bolao_id
  where v.codigo = '$COD' and c.estado <> 'livre'" | tail -1)
DUPLAS=$(psql_pg -c "select count(*) from (select c.numero from public.cota c join public.convite v on v.bolao_id = c.bolao_id
  where v.codigo = '$COD' group by c.numero having count(*) > 1) x" | tail -1)
if grep -q "reserva \[10\]" <<<"$A_SAIDA" && grep -q "cotas_esgotadas" <<<"$B_SAIDA" \
   && [[ "$TOMADAS" == "10" && "$DUPLAS" == "0" ]]; then
  echo "F05_ultima_cota: ok (A levou a cota 10; B esperou a trava e recebeu cotas_esgotadas; 10 de 10 tomadas)"
else
  echo "F05_ultima_cota: FALHOU (tomadas=$TOMADAS, duplicadas=$DUPLAS)"; exit 1
fi
