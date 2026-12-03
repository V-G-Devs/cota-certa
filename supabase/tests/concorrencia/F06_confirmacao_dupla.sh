#!/usr/bin/env bash
# F06 Review Focus 1 — o organizador confirma a mesma reserva em duas abas ao mesmo tempo, contra o
# banco local. Ana reserva 2 cotas e avisa "Já paguei". Sessão A (aba 1) confirma e segura a transação
# 2 s; sessão B (aba 2) confirma no meio com outra chave: espera a trava do bolão e recebe
# `pagamento_ja_confirmado` no item. No fim: um pagamento confirmado e uma alocação ativa por cota.
# Cria os dados de teste e apaga tudo ao sair (a auditoria é imutável por trigger; a limpeza desliga
# os triggers só nesta sessão do postgres).
# Uso: bash supabase/tests/concorrencia/F06_confirmacao_dupla.sh
set -euo pipefail
CONTAINER="${CONTAINER:-supabase_db_cota-certa}"
F_ORG=+5569999998821
F_ANA=+5569999998822
FONES="'$F_ORG','$F_ANA'"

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
delete from public.ajuste_cota where bolao_id in (select id from b_);
delete from public.pagamento_cota where pagamento_id in (select id from public.pagamento where bolao_id in (select id from b_));
delete from public.pagamento where bolao_id in (select id from b_);
delete from public.ciencia_chave_pix where participante_id in (select id from public.participante where bolao_id in (select id from b_));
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

# Usuários com telefone verificado e termos aceitos; o organizador cria e publica; Ana reserva e avisa.
DADOS=$(psql_pg <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at)
select gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', f, now(), now(), now()
  from unnest(array[$FONES]) f;
update public.perfil p set nome = 'Teste Dupla', nome_curto = 'Teste', verificado_em = now()
  from auth.users u where u.id = p.auth_id and u.phone in ($FONES);
insert into public.aceite_conta (perfil_id, documento_id, declarou_18, origem, hash_documento)
select p.id, d.id, true, 'web', d.hash
  from public.perfil p join auth.users u on u.id = p.auth_id
  cross join (select distinct on (dl.tipo) dl.* from public.documento_legal dl
               where dl.obrigatorio and dl.publicado_em <= now() order by dl.tipo, dl.versao desc) d
 where u.phone in ($FONES);
$(entrar "$F_ORG")
create temp table novo_ as select (public.criar_bolao('Bolão dupla', (public.listar_concursos_disponiveis()->0->>'id')::uuid,
  'floresta', 'dupla-' || gen_random_uuid()) ->> 'bolao_id')::uuid as id;
select public.editar_rascunho((select id from novo_), '{"chave_pix_tipo":"cpf","chave_pix":"529.982.247-25",
  "nome_recebedor":"Carlos A. Silva","cota_ct":2500,"total_cotas":10,"max_por_pessoa":4}') is not null;
select public.publicar_bolao((select id from novo_), 'dupla-pub-' || gen_random_uuid()) is not null;
reset role;
create temp table cod_ as select c.codigo from public.convite c where c.bolao_id = (select id from novo_) and c.finalidade = 'participacao';
grant select on cod_ to authenticated;
$(entrar "$F_ANA")
create temp table res_ as select (public.reservar_cotas((select codigo from cod_), 2, 'Ana Dupla', null, true, 1,
  'dupla-res-' || gen_random_uuid()) ->> 'reserva_id')::uuid as id;
select public.informar_pagamento((select id from res_)) ->> 'estado';
reset role;
select (select id from novo_) || ' ' || (select id from res_);
SQL
)
read -r BOLAO RESERVA <<<"$DADOS"
echo "bolão de teste: $BOLAO, reserva: $RESERVA"

confirmar() { # $1 chave, $2 segundos segurando a transação
  psql_pg <<SQL 2>&1
$(entrar "$F_ORG")
begin;
select 'lote ' || (public.conciliar_pagamentos_manuais('$BOLAO',
  jsonb_build_array(jsonb_build_object('reserva_id', '$RESERVA', 'decisao', 'confirmar')), '$1') -> 'itens' -> 0)::text;
select pg_sleep($2);
commit;
SQL
}

confirmar "dupla-aba-1-$RESERVA" 2 >"${TMPDIR:-/tmp}/f06_dupla_a.txt" &
A=$!
sleep 0.7
B_SAIDA=$(confirmar "dupla-aba-2-$RESERVA" 0 || true)
wait $A || true
A_SAIDA=$(cat "${TMPDIR:-/tmp}/f06_dupla_a.txt")
echo "aba 1: $A_SAIDA"
echo "aba 2: $B_SAIDA"

CONFIRMADOS=$(psql_pg -c "select count(*) from public.pagamento where reserva_id = '$RESERVA' and estado = 'confirmado'" | tail -1)
ATIVAS=$(psql_pg -c "select count(*) from public.pagamento_cota pc join public.cota c on c.id = pc.cota_id
  where c.reserva_id = '$RESERVA' and pc.ativo" | tail -1)
PAGAS=$(psql_pg -c "select count(*) from public.cota where reserva_id = '$RESERVA' and estado = 'paga'" | tail -1)
if grep -q '"estado": "confirmado"' <<<"$A_SAIDA" && grep -q '"erro": "pagamento_ja_confirmado"' <<<"$B_SAIDA" \
   && [[ "$CONFIRMADOS" == "1" && "$ATIVAS" == "2" && "$PAGAS" == "2" ]]; then
  echo "F06_confirmacao_dupla: ok (aba 1 confirmou; aba 2 esperou a trava e recebeu pagamento_ja_confirmado; 1 pagamento, 2 alocações)"
else
  echo "F06_confirmacao_dupla: FALHOU (confirmados=$CONFIRMADOS, alocacoes_ativas=$ATIVAS, pagas=$PAGAS)"; exit 1
fi
