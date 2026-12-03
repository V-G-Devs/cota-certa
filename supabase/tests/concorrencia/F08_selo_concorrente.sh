#!/usr/bin/env bash
# F08 Review Focus 1 — selo automático e selo manual ao mesmo tempo, contra o banco local.
# Sessão A (pg_cron simulado) roda interno.selar_vencidos() e segura a transação 2 s; sessão B
# (organizador) toca "Selar" no meio: espera a trava do bolão e recebe o MESMO selo (origem
# automatico), sem novo hash nem novo evento. No fim: uma lista selada e um evento lista_selada.
# Cria os dados de teste e apaga tudo ao sair (a lista selada e a auditoria são imutáveis por trigger;
# a limpeza desliga os triggers só nesta sessão do postgres).
# O job real selar_no_limite do pg_cron fica pausado durante o teste e é reativado ao sair: sem isso
# ele podia selar o bolão (selo_limite_em já vencido) antes da sessão A e o teste falhava às vezes.
# A corrida continua a mesma: a sessão A roda interno.selar_vencidos(), o mesmo corpo do job.
# Uso: bash supabase/tests/concorrencia/F08_selo_concorrente.sh
set -euo pipefail
CONTAINER="${CONTAINER:-supabase_db_cota-certa}"
F_ORG=+5569999998831

psql_pg() { docker exec -i "$CONTAINER" psql -X -q -At -v ON_ERROR_STOP=1 -U postgres -d postgres "$@"; }

entrar() {
  cat <<SQL
select set_config('request.jwt.claims', json_build_object('sub', u.id, 'role', 'authenticated',
  'amr', json_build_array(json_build_object('method', 'otp', 'timestamp', extract(epoch from now())::bigint)))::text, false)
  from auth.users u where u.phone = '$1';
set role authenticated;
SQL
}

# Estado do job antes do teste, para devolver exatamente como estava.
JOB_ATIVO=$(psql_pg -c "select coalesce((select active from cron.job where jobname = 'selar_no_limite'), false)" | tail -1)
pausar_job() {
  psql_pg -c "select cron.alter_job(jobid, active := $1) from cron.job where jobname = 'selar_no_limite'" >/dev/null
}

limpar() {
  if [[ "$JOB_ATIVO" == "t" ]]; then pausar_job true || true; fi
  docker exec -i "$CONTAINER" psql -X -q -U postgres -d postgres >/dev/null 2>&1 <<SQL || true
set session_replication_role = replica;
create temp table b_ as select b.id from public.bolao b join public.perfil p on p.id = b.organizador_id
  join auth.users u on u.id = p.auth_id where u.phone = '$F_ORG';
delete from public.ocorrencia_privado where ocorrencia_id in (select id from public.ocorrencia where bolao_id in (select id from b_));
delete from public.ocorrencia where bolao_id in (select id from b_);
delete from public.jogo where lista_id in (select id from public.lista_jogos where bolao_id in (select id from b_));
delete from public.lista_jogos where bolao_id in (select id from b_);
delete from public.fechamento where bolao_id in (select id from b_);
delete from public.notificacao where bolao_id in (select id from b_);
delete from public.evento_auditoria where bolao_id in (select id from b_);
delete from public.bolao_papel where bolao_id in (select id from b_);
delete from public.bolao where id in (select id from b_);
delete from public.perfil where auth_id in (select id from auth.users where phone = '$F_ORG');
delete from auth.users where phone = '$F_ORG';
SQL
}
trap limpar EXIT
limpar
pausar_job false
# Espera uma execução do job que já tivesse começado antes da pausa terminar.
psql_pg -c "select pg_sleep(0.2)" >/dev/null

# Bolão fechado, conciliação finalizada, candidata final de 2 jogos e selo_limite_em já vencido.
DADOS=$(psql_pg <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at)
values (gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$F_ORG', now(), now(), now());
update public.perfil p set nome = 'Org Selo', nome_curto = 'Org', verificado_em = now()
  from auth.users u where u.id = p.auth_id and u.phone = '$F_ORG';
create temp table ids_ as select gen_random_uuid() as bolao, extensions.digest('base-f08-concorrencia', 'sha256') as base;
insert into public.bolao (
  id, organizador_id, concurso_id, nome, cor, estado, tipo, canal_registro, modo_pix,
  modo_numeros, formato, cota_ct, total_cotas, max_por_pessoa,
  fecha_em, fechado_em, conciliacao_ate, selo_limite_em, config_versao_id, semente_cifrada
)
select i.bolao, p.id, c.id, 'Bolao selo concorrente', 'floresta', 'fechado', 'amigos', 'loterica', 'simples',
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
select (select bolao from ids_) || ' ' || (select id from lista_);
SQL
)
read -r BOLAO LISTA <<<"$DADOS"
echo "bolão de teste: $BOLAO, lista: $LISTA"

# Sessão A: o job do selo automático pega a trava e segura 2 s.
psql_pg >"${TMPDIR:-/tmp}/f08_selo_a.txt" 2>&1 <<SQL &
begin;
select 'auto ' || interno.selar_vencidos();
select pg_sleep(2);
commit;
SQL
A=$!
sleep 0.7
# Sessão B: o organizador toca "Selar" no meio.
B_SAIDA=$(psql_pg 2>&1 <<SQL || true
$(entrar "$F_ORG")
select 'manual ' || public.selar_lista('$BOLAO', '$LISTA')::text;
SQL
)
wait $A || true
A_SAIDA=$(cat "${TMPDIR:-/tmp}/f08_selo_a.txt")
echo "job:         $A_SAIDA"
echo "organizador: $B_SAIDA"

SELADAS=$(psql_pg -c "select count(*) from public.lista_jogos where bolao_id = '$BOLAO' and selada_em is not null" | tail -1)
EVENTOS=$(psql_pg -c "select count(*) from public.evento_auditoria where bolao_id = '$BOLAO' and tipo = 'lista_selada'" | tail -1)
HASH=$(psql_pg -c "select encode(hash, 'hex') from public.lista_jogos where id = '$LISTA'" | tail -1)
ESTADO=$(psql_pg -c "select estado from public.bolao where id = '$BOLAO'" | tail -1)
JOB_DEPOIS=$(psql_pg -c "select active from cron.job where jobname = 'selar_no_limite'" | tail -1)
echo "job selar_no_limite pausado durante o teste (ativo=$JOB_DEPOIS; volta a $JOB_ATIVO ao sair)"
if grep -q '^auto 1' <<<"$A_SAIDA" && grep -q '"origem": "automatico"' <<<"$B_SAIDA" && grep -q "\"hash\": \"$HASH\"" <<<"$B_SAIDA" \
   && [[ "$SELADAS" == "1" && "$EVENTOS" == "1" && "$ESTADO" == "montado" ]]; then
  echo "F08_selo_concorrente: ok (job selou; organizador esperou a trava e recebeu o mesmo selo; 1 lista selada, 1 evento)"
else
  echo "F08_selo_concorrente: FALHOU (seladas=$SELADAS, eventos=$EVENTOS, estado=$ESTADO)"; exit 1
fi
