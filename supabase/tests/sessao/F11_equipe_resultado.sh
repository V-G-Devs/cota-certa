#!/usr/bin/env bash
# F11 (integração, revisão) — resultado manual pelo SQL da equipe com logins próprios (session_user = eq_*,
# membros de cota_equipe), o caminho que o pgTAP não alcança (roda como postgres, D-14.7 / L-70):
# duas pessoas DIFERENTES sobre o mesmo hash; quem propõe conta como a primeira; ninguém confirma em nome
# de outra pessoa; login sem papel `resultado` não propõe; o login não grava como API, não aplica a
# conferência e não lê as tabelas direto; o vínculo do operador fica registrado.
# Roda contra o banco local (container do `supabase start`), conexão local `trust`, sem senha.
# Uso: bash supabase/tests/sessao/F11_equipe_resultado.sh
set -euo pipefail
CONTAINER="${CONTAINER:-supabase_db_cota-certa}"
ANA=eq_f11_ana_teste
BIA=eq_f11_bia_teste
CAU=eq_f11_cau_teste
FONE_A=+5569999997111
FONE_B=+5569999997112
FONE_C=+5569999997113
NUMERO=9951

psql_como() { docker exec -i "$CONTAINER" psql -X -q -At -v ON_ERROR_STOP=1 -h 127.0.0.1 -U "$1" -d postgres; }

limpar() {
  docker exec -i "$CONTAINER" psql -X -q -U postgres -d postgres >/dev/null 2>&1 <<SQL || true
set session_replication_role = replica;
delete from public.resultado_confirmacao where resultado_id in (select r.id from public.resultado r join public.concurso c on c.id = r.concurso_id where c.numero = $NUMERO);
delete from public.resultado where concurso_id in (select id from public.concurso where numero = $NUMERO);
delete from public.concurso where numero = $NUMERO;
delete from public.comando_idempotente where escopo in (select 'confirmar_resultado:' || p.id from public.perfil p join auth.users u on u.id = p.auth_id where u.phone in ('$FONE_A', '$FONE_B', '$FONE_C'));
delete from public.equipe_papel where perfil_id in (select p.id from public.perfil p join auth.users u on u.id = p.auth_id where u.phone in ('$FONE_A', '$FONE_B', '$FONE_C'));
delete from public.perfil where auth_id in (select id from auth.users where phone in ('$FONE_A', '$FONE_B', '$FONE_C'));
delete from auth.users where phone in ('$FONE_A', '$FONE_B', '$FONE_C');
set session_replication_role = origin;
drop role if exists $ANA;
drop role if exists $BIA;
drop role if exists $CAU;
SQL
}
trap limpar EXIT
limpar

psql_como postgres >/dev/null <<SQL
create role $ANA login in role cota_equipe;
create role $BIA login in role cota_equipe;
create role $CAU login in role cota_equipe;
insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at)
select gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', f, now(), now(), now()
  from unnest(array['$FONE_A', '$FONE_B', '$FONE_C']) f;
insert into public.perfil (auth_id, nome) select id, 'Equipe F11' from auth.users where phone in ('$FONE_A', '$FONE_B', '$FONE_C')
  on conflict (auth_id) do update set nome = excluded.nome;
insert into public.equipe_papel (perfil_id, papel, ativo, db_role, motivo)
select p.id, 'resultado', true, case u.phone when '$FONE_A' then '$ANA' else '$BIA' end, 'teste F11 sessao'
  from public.perfil p join auth.users u on u.id = p.auth_id where u.phone in ('$FONE_A', '$FONE_B');
-- o terceiro login tem outro papel da equipe, não o de resultado
insert into public.equipe_papel (perfil_id, papel, ativo, db_role, motivo)
select p.id, 'triagem', true, '$CAU', 'teste F11 sessao'
  from public.perfil p join auth.users u on u.id = p.auth_id where u.phone = '$FONE_C';
insert into public.concurso (config_id, modalidade, numero, nome, fuso, encerra_apostas_em, sorteio_previsto_em, origem_calendario)
select cfg.id, 'megasena', $NUMERO, 'Concurso F11 sessao', 'America/Sao_Paulo',
       '2026-12-31 17:00:00-03', '2026-12-31 20:00:00-03', 'teste F11 sessao'
  from public.config_loteria cfg where cfg.modalidade = 'megasena' and cfg.versao = 1;
SQL
PA=$(echo "select p.id from public.perfil p join auth.users u on u.id = p.auth_id where u.phone = '$FONE_A';" | psql_como postgres)
PB=$(echo "select p.id from public.perfil p join auth.users u on u.id = p.auth_id where u.phone = '$FONE_B';" | psql_como postgres)
PC=$(echo "select p.id from public.perfil p join auth.users u on u.id = p.auth_id where u.phone = '$FONE_C';" | psql_como postgres)
CONC=$(echo "select id from public.concurso where numero = $NUMERO;" | psql_como postgres)

falhas=0
confere() { # descrição, esperado, obtido
  if [[ "$2" == "$3" ]]; then echo "ok - $1"; else echo "not ok - $1 (esperado '$2', obtido '$3')"; falhas=$((falhas + 1)); fi
}
erro() { # login, sql → primeira linha de ERROR
  echo "$2" | psql_como "$1" 2>&1 | grep -m1 -o 'ERROR:  [a-z_ ]*' || true
}
DZ="'{4,10,17,29,44,55}'::smallint[]"

confere "login sem papel resultado não propõe" "ERROR:  sem_permissao" \
  "$(erro $CAU "select interno.propor_resultado('$CONC', 'manual', $DZ, '{}', null, '$PC');")"
confere "ninguém propõe em nome de outra pessoa" "ERROR:  sem_permissao" \
  "$(erro $ANA "select interno.propor_resultado('$CONC', 'manual', $DZ, '{}', null, '$PB');")"
confere "claims forjados não abrem o caminho da Edge" "ERROR:  sem_permissao" \
  "$(erro $ANA "select set_config('request.jwt.claims', '{\"role\":\"service_role\"}', false); select interno.propor_resultado('$CONC', 'manual', $DZ, '{}', null, '$PB');")"
confere "login da equipe não grava como API" "ERROR:  sem_permissao" \
  "$(erro $ANA "select interno.propor_resultado('$CONC', 'api_caixa', $DZ, '{}');")"

RID=$(echo "select (interno.propor_resultado('$CONC', 'manual', $DZ, '{}', null, '$PA')).id;" | psql_como $ANA)
confere "proposta nasce provisória" "provisorio" "$(echo "select estado from public.resultado where id = '$RID';" | psql_como postgres)"
confere "quem propôs não confirma de novo" "ERROR:  operador_repetido" \
  "$(erro $ANA "select interno.confirmar_resultado('$RID', '$PA', $DZ, '{}');")"
confere "ninguém confirma em nome de outra pessoa" "ERROR:  sem_permissao" \
  "$(erro $ANA "select interno.confirmar_resultado('$RID', '$PB', $DZ, '{}');")"
confere "segunda pessoa com dezena diferente não confirma" "ERROR:  conteudo_diferente" \
  "$(erro $BIA "select interno.confirmar_resultado('$RID', '$PB', '{4,10,17,29,44,56}', '{}');")"
confere "segunda pessoa diferente sobre o mesmo hash torna oficial" "oficial" \
  "$(echo "select (interno.confirmar_resultado('$RID', '$PB', $DZ, '{}', 'conf-sessao-bia-01')).estado;" | psql_como $BIA)"
confere "reenvio da mesma ação (mesma chave) devolve o oficial" "oficial"   "$(echo "select (interno.confirmar_resultado('$RID', '$PB', $DZ, '{}', 'conf-sessao-bia-01')).estado;" | psql_como $BIA)"
confere "outra ação da mesma pessoa continua recusada" "ERROR:  versao_desatualizada"   "$(erro $BIA "select interno.confirmar_resultado('$RID', '$PB', $DZ, '{}', 'conf-sessao-bia-02');")"
confere "duas confirmações de pessoas diferentes, com vínculo registrado" "2|2|2" \
  "$(echo "select count(*) || '|' || count(distinct operador_id) || '|' || count(*) filter (where vinculo ? 'tem_vinculo') from public.resultado_confirmacao where resultado_id = '$RID';" | psql_como postgres)"

confere "login não lê resultado direto" "1" "$(echo "select id from public.resultado;" | psql_como $ANA 2>&1 | grep -c 'permission denied')"
confere "login não lê confirmações direto" "1" "$(echo "select * from public.resultado_confirmacao;" | psql_como $ANA 2>&1 | grep -c 'permission denied')"
confere "login não aplica a conferência" "1" \
  "$(echo "select interno.aplicar_resultado('$CONC', '$RID', '[]');" | psql_como $ANA 2>&1 | grep -c 'permission denied')"

if [[ $falhas -gt 0 ]]; then echo "F11_equipe_resultado: $falhas falha(s)"; exit 1; fi
echo "F11_equipe_resultado: tudo certo"
