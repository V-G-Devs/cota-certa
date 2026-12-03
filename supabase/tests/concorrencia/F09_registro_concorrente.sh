#!/usr/bin/env bash
# F09 — marcação e conclusão do registro ao mesmo tempo, contra o banco local (trava do bolão).
# Bolão montado com 2 jogos. Na aba 1 o organizador marca o jogo 2 e a transação fica aberta 2 s;
# na aba 2, com a folha antiga (jogo 2 pendente), ele conclui declarando o jogo 2 não registrado.
# A aba 2 espera a trava, relê o registro e recebe particao_invalida: nenhuma versão nao_registrado,
# nenhuma devolução, bolão continua montado e o jogo 2 fica registrado.
# Cria os dados de teste e apaga tudo ao sair (lista selada, registro e auditoria são imutáveis por
# trigger; a limpeza desliga os triggers só nesta sessão do postgres).
# Uso: bash supabase/tests/concorrencia/F09_registro_concorrente.sh
set -euo pipefail
CONTAINER="${CONTAINER:-supabase_db_cota-certa}"
F_ORG=+5569999998841

psql_pg() { docker exec -i "$CONTAINER" psql -X -q -At -v ON_ERROR_STOP=1 -U postgres -d postgres "$@"; }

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
delete from public.ocorrencia_privado where ocorrencia_id in (select id from public.ocorrencia where bolao_id in (select id from b_));
delete from public.ocorrencia where bolao_id in (select id from b_);
delete from public.registro_jogo where jogo_id in (select j.id from public.jogo j join public.lista_jogos l on l.id = j.lista_id where l.bolao_id in (select id from b_));
delete from public.ajuste_cota where bolao_id in (select id from b_);
delete from public.jogo where lista_id in (select id from public.lista_jogos where bolao_id in (select id from b_));
delete from public.lista_jogos where bolao_id in (select id from b_);
delete from public.fechamento where bolao_id in (select id from b_);
delete from public.notificacao where bolao_id in (select id from b_);
delete from public.evento_auditoria where bolao_id in (select id from b_);
delete from public.bolao_papel where bolao_id in (select id from b_);
delete from public.bolao where id in (select id from b_);
delete from public.comando_idempotente where ator_ref in (select p.id from public.perfil p join auth.users u on u.id = p.auth_id where u.phone = '$F_ORG');
delete from public.perfil where auth_id in (select id from auth.users where phone = '$F_ORG');
delete from auth.users where phone = '$F_ORG';
SQL
}
trap limpar EXIT
limpar

# Bolão fechado, conciliação finalizada, candidata final de 2 jogos e selo_limite_em já vencido.
DADOS=$(psql_pg <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at)
values (gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$F_ORG', now(), now(), now());
update public.perfil p set nome = 'Org Registro', nome_curto = 'Org', verificado_em = now()
  from auth.users u where u.id = p.auth_id and u.phone = '$F_ORG';
create temp table ids_ as select gen_random_uuid() as bolao, extensions.digest('base-f09-concorrencia', 'sha256') as base;
insert into public.bolao (
  id, organizador_id, concurso_id, nome, cor, estado, tipo, canal_registro, modo_pix,
  modo_numeros, formato, cota_ct, total_cotas, max_por_pessoa,
  fecha_em, fechado_em, conciliacao_ate, selo_limite_em, config_versao_id, semente_cifrada
)
select i.bolao, p.id, c.id, 'Bolao registro concorrente', 'floresta', 'fechado', 'amigos', 'loterica', 'simples',
       'sugestoes', 'so6', 600, 2, 2, now() - interval '4 hours', now() - interval '4 hours',
       now() - interval '2 hours', now() - interval '1 minute', cfg.id,
       interno.cifrar(repeat('00', 31) || '07')
  from ids_ i
  join public.perfil p on p.auth_id = (select id from auth.users where phone = '$F_ORG')
  cross join lateral (select id from public.concurso where modalidade = 'megasena' order by numero limit 1) c
  cross join lateral (select id from public.config_loteria where modalidade = 'megasena' and versao = 1) cfg;
update public.bolao b set compromisso_semente = interno.compromisso_semente(b.id, decode(repeat('00', 31) || '07', 'hex'))
  where b.id = (select bolao from ids_);
insert into public.bolao_papel (bolao_id, perfil_id, papel)
select i.bolao, b.organizador_id, 'organizador' from ids_ i join public.bolao b on b.id = i.bolao;
insert into public.fechamento (bolao_id, corte_em, entrada_canonica, entrada_hash, algoritmo_versao,
  total_pago_ct, taxas_dedutiveis_ct, orcamento_ct, finalizado_em, base_final_hash)
select i.bolao, now() - interval '4 hours', '{}', extensions.digest('{}', 'sha256'), 'montagem-v1',
       1200, 0, 1200, now() - interval '2 hours', i.base
  from ids_ i;
create temp table lista_ as
with l as (
  insert into public.lista_jogos (bolao_id, fechamento_id, versao, base, base_hash, formato, custo_ct, sobra_ct)
  select i.bolao, f.id, 1, 'final', i.base, 'so6', 1200, 0
    from ids_ i join public.fechamento f on f.bolao_id = i.bolao
  returning id)
select id from l;
insert into public.jogo (lista_id, ordem, dezenas, custo_ct, origem)
select id, 1, '{6,10,17,23,41,58}'::smallint[], 600, 'ranking' from lista_
union all select id, 2, '{3,10,17,29,44,51}'::smallint[], 600, 'ranking' from lista_;
select interno.selar((select bolao from ids_), (select id from lista_), 'automatico') is not null;
create temp table jogos_ as select ordem, id from public.jogo where lista_id = (select id from lista_);
grant select on jogos_ to authenticated;
$(entrar "$F_ORG")
select public.marcar_registro_jogo((select id from jogos_ where ordem = 1), 1, 'f09-corrida-m1-' || gen_random_uuid()) is not null;
reset role;
select (select bolao from ids_) || ' ' || (select id from jogos_ where ordem = 2);
SQL
)
read -r BOLAO JOGO2 <<<"$DADOS"
echo "bolão de teste: $BOLAO, jogo 2: $JOGO2"

# Aba 1: marca o jogo 2 e segura a transação 2 s.
psql_pg >"${TMPDIR:-/tmp}/f09_registro_a.txt" 2>&1 <<SQL &
$(entrar "$F_ORG")
begin;
select 'marcou ' || (public.marcar_registro_jogo('$JOGO2', 1, 'f09-corrida-m2-$JOGO2') ->> 'status');
select pg_sleep(2);
commit;
SQL
A=$!
sleep 0.7
# Aba 2: conclui com a folha antiga, declarando o jogo 2 como não registrado.
B_SAIDA=$(psql_pg 2>&1 <<SQL || true
$(entrar "$F_ORG")
select 'concluiu ' || public.concluir_registro('$BOLAO', 600, array['$JOGO2']::uuid[], 'Folha antiga', 'f09-corrida-r-$JOGO2')::text;
SQL
)
wait $A || true
A_SAIDA=$(cat "${TMPDIR:-/tmp}/f09_registro_a.txt")
echo "aba 1: $A_SAIDA"
echo "aba 2: $B_SAIDA"

NAO_REG=$(psql_pg -c "select count(*) from public.registro_jogo where jogo_id = '$JOGO2' and status = 'nao_registrado'" | tail -1)
AJUSTES=$(psql_pg -c "select count(*) from public.ajuste_cota where bolao_id = '$BOLAO'" | tail -1)
VIGENTE=$(psql_pg -c "select status from interno.registro_vigente where jogo_id = '$JOGO2'" | tail -1)
ESTADO=$(psql_pg -c "select estado from public.bolao where id = '$BOLAO'" | tail -1)
if grep -q '^marcou registrado' <<<"$A_SAIDA" && grep -q 'particao_invalida' <<<"$B_SAIDA"    && [[ "$NAO_REG" == "0" && "$AJUSTES" == "0" && "$VIGENTE" == "registrado" && "$ESTADO" == "montado" ]]; then
  echo "F09_registro_concorrente: ok (aba 1 marcou; aba 2 esperou a trava e recebeu particao_invalida; sem devolucao)"
else
  echo "F09_registro_concorrente: FALHOU (nao_registrado=$NAO_REG, ajustes=$AJUSTES, vigente=$VIGENTE, estado=$ESTADO)"; exit 1
fi
