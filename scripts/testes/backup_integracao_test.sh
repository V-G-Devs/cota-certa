#!/usr/bin/env bash
# Integração real do backup (F17.9): somente Supabase LOCAL descartável. Reset antes e depois.
# Seed de produção com o concurso FICTÍCIO 9999, um bolão com pagamento confirmado e cadeia de
# auditoria, dump.sh local (modo de teste sem cifra: age não é exigido aqui), restaurar_local.sh e
# comparação tabela a tabela antes × depois.
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ ${COTA_F17_LOCAL:-} == 1 ]] || { echo 'Defina COTA_F17_LOCAL=1: este teste reseta o Supabase local.' >&2; exit 2; }
for c in psql pg_dump pg_restore supabase; do
  command -v "$c" >/dev/null || { echo "FALHA: $c indisponivel" >&2; exit 2; }
done
DB='host=127.0.0.1 port=54322 dbname=postgres user=postgres'
unset PGSERVICE PGHOST PGHOSTADDR PGPORT PGDATABASE PGUSER
# Autenticação via pgpass/PGPASSFILE ou PGPASSWORD do banco local; nunca imprima credenciais.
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
psql_local() { psql -X -w "$DB" -v ON_ERROR_STOP=1 "$@"; }

# 9999 é EXCLUSIVAMENTE fixture local, nunca uma confirmação da CAIXA.
psql_local -q -v numero_concurso=9999 -v sorteio_previsto_em=2027-01-01T20:00:00-03:00 \
  -v origem_calendario='TESTE LOCAL F17; NAO OFICIAL' -f supabase/seed_producao.sql >/dev/null

F_ORG=+5569999997761
F_ANA=+5569999997762
entrar() {
  cat <<SQL
select set_config('request.jwt.claims', json_build_object('sub', u.id, 'role', 'authenticated',
  'amr', json_build_array(json_build_object('method', 'otp', 'timestamp', extract(epoch from now())::bigint)))::text, false)
  from auth.users u where u.phone = '$1';
set role authenticated;
SQL
}
# Dado de domínio: organizador cria e publica; Ana reserva, avisa e o organizador confirma o Pix.
psql_local -q -At >"$tmp/dados" <<SQL
insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at)
select gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', f, now(), now(), now()
  from unnest(array['$F_ORG', '$F_ANA']) f;
update public.perfil p set nome = 'Teste Backup', nome_curto = 'Backup', verificado_em = now()
  from auth.users u where u.id = p.auth_id and u.phone in ('$F_ORG', '$F_ANA');
insert into public.aceite_conta (perfil_id, documento_id, declarou_18, origem, hash_documento)
select p.id, d.id, true, 'web', d.hash
  from public.perfil p join auth.users u on u.id = p.auth_id
  cross join (select distinct on (dl.tipo) dl.* from public.documento_legal dl
               where dl.obrigatorio and dl.publicado_em <= now() order by dl.tipo, dl.versao desc) d
 where u.phone in ('$F_ORG', '$F_ANA');
$(entrar "$F_ORG")
create temp table novo_ as select (public.criar_bolao('Bolão backup', (public.listar_concursos_disponiveis()->0->>'id')::uuid,
  'floresta', 'backup-' || gen_random_uuid()) ->> 'bolao_id')::uuid as id;
select public.editar_rascunho((select id from novo_), '{"chave_pix_tipo":"cpf","chave_pix":"529.982.247-25",
  "nome_recebedor":"Carlos A. Silva","cota_ct":2500,"total_cotas":10,"max_por_pessoa":4}') is not null;
select public.publicar_bolao((select id from novo_), 'backup-pub-' || gen_random_uuid()) is not null;
reset role;
create temp table cod_ as select c.codigo from public.convite c where c.bolao_id = (select id from novo_) and c.finalidade = 'participacao';
grant select on cod_ to authenticated;
$(entrar "$F_ANA")
create temp table res_ as select (public.reservar_cotas((select codigo from cod_), 2, 'Ana Backup', null, true, 1,
  'backup-res-' || gen_random_uuid()) ->> 'reserva_id')::uuid as id;
select public.informar_pagamento((select id from res_)) ->> 'estado';
reset role;
$(entrar "$F_ORG")
select public.conciliar_pagamentos_manuais((select id from novo_),
  jsonb_build_array(jsonb_build_object('reserva_id', (select id from res_), 'decisao', 'confirmar')), 'backup-conc-' || gen_random_uuid()) is not null;
reset role;
-- Fator TOTP fictício (equipe usa MFA) e sequence adiantada além do maior id: o restore precisa
-- trazer o valor da sequence (SEQUENCE SET), não só os dados.
insert into auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at, secret)
select gen_random_uuid(), u.id, 'totp backup', 'totp', 'verified', now(), now(), 'SEGREDO-FICTICIO-TESTE'
  from auth.users u where u.phone = '$F_ORG';
select nextval('public.ocorrencia_decisao_id_seq') from generate_series(1, 7);
SQL
contar() { psql_local -At -c "$1" | tr -d '\r'; }

# PGX-400: o dump traz uma configuração v2 publicada pela F15 (dois operadores) com teto de 100
# participantes. A fumaça de lançamento (teto 50) reprovaria; a restauração confere só a estrutura.
psql_local -q <<'SQL'
grant cota_equipe to postgres with inherit true;
insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000f1791', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '5500931790001', now(), '{}', '{}', now(), now()),
       ('00000000-0000-4000-8000-0000000f1792', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '5500931790002', now(), '{}', '{}', now(), now());
insert into public.equipe_papel (perfil_id, papel, db_role, motivo)
select p.id, 'configuracao', case u.phone when '5500931790001' then session_user::text else 'eq_backup_b' end, 'teste backup v2'
  from public.perfil p join auth.users u on u.id = p.auth_id where u.phone in ('5500931790001', '5500931790002');
SQL
proposta=$(psql_local -At -c "select public.propor_configuracao('megasena', 1,
    jsonb_build_object('limites_canal', jsonb_set(c.limites_canal, '{amigos,participantes_max}', '100')),
    now(), 'teste backup v2')
  from public.config_loteria c where c.modalidade = 'megasena' and c.versao = 1" | tr -d '\r')
psql_local -q -c "update public.equipe_papel set db_role = 'eq_backup_a' where db_role = session_user::text;
  update public.equipe_papel set db_role = session_user::text where db_role = 'eq_backup_b';"
psql_local -q -c "select public.publicar_configuracao('$proposta', 'Conferido: teste backup v2')" >/dev/null
[[ $(contar "select max(versao) from public.config_loteria where estado = 'publicada'") == 2 ]] \
  || { echo 'FALHA: preparo sem configuracao v2 publicada'; exit 1; }
if psql_local -f scripts/lancamento/fumaca.sql >/dev/null 2>&1; then
  echo 'FALHA: preparo nao exercita a v2 (fumaca de lancamento aceitou teto 100 sem -v)'; exit 1
fi
[[ $(contar "select count(*) from public.pagamento where estado = 'confirmado'") == 1 ]] \
  || { echo 'FALHA: preparo sem pagamento confirmado'; exit 1; }
eventos=$(contar 'select count(*) from public.evento_auditoria')
[[ $eventos -ge 3 ]] || { echo "FALHA: preparo com poucos eventos de auditoria ($eventos)"; exit 1; }

# Impressão digital de todas as tabelas de public/interno e das colunas estáveis de auth.users.
# interno.cron_job_visto fica de fora: o job alerta_saude grava nela a cada rodada.
digital() {
  psql_local -At <<'SQL' | tr -d '\r'
select format('select %L, count(*), md5(coalesce(string_agg(x::text, ''|'' order by x::text), '''')) from %s x',
              c.oid::regclass, c.oid::regclass)
  from pg_class c
 where c.relnamespace in ('public'::regnamespace, 'interno'::regnamespace) and c.relkind in ('r', 'p')
   and not c.relispartition and c.oid <> 'interno.cron_job_visto'::regclass
 order by c.oid::regclass::text
\gexec
select 'auth.users', count(*), md5(coalesce(string_agg(concat_ws(',', id, phone, phone_confirmed_at), '|' order by id), '')) from auth.users;
select 'auth.identities', count(*), md5(coalesce(string_agg(id::text, '|' order by id), '')) from auth.identities;
select 'auth.mfa_factors', count(*), md5(coalesce(string_agg(x::text, '|' order by x.id), '')) from auth.mfa_factors x;
select format('select %L, last_value, is_called from %s', 'seq ' || c.relnamespace::regnamespace || '.' || c.relname, c.oid::regclass)
  from pg_class c
 where c.relnamespace in ('public'::regnamespace, 'interno'::regnamespace) and c.relkind = 'S'
 order by c.oid::regclass::text
\gexec
SQL
}
digital >"$tmp/antes"
grep -q '^seq public.ocorrencia_decisao_id_seq|7|t$' "$tmp/antes" || { echo 'FALHA: digital sem a sequence adiantada'; exit 1; }
grep -q '^auth.mfa_factors|1|' "$tmp/antes" || { echo 'FALHA: digital sem o fator MFA'; exit 1; }

export BACKUP_DIR="$tmp/backups" COTA_DUMP_SEM_CIFRA_TESTE=1
bash scripts/lancamento/dump.sh local | tee "$tmp/dump_saida"
arquivo=$(sed -n 's/^DUMP OK //p' "$tmp/dump_saida")
[[ -f "$arquivo" ]] || { echo 'FALHA: dump.sh não gerou arquivo'; exit 1; }
# Lista branca do auth: só users, identities e mfa_factors levam dados.
auth_dados=$(pg_restore --list "$arquivo" | tr -d '\r' | awk '$4 == "TABLE" && $5 == "DATA" && $6 == "auth" {print $7}' | sort | tr '\n' ' ')
[[ $auth_dados == 'identities mfa_factors users ' ]] || { echo "FALHA: dados do auth no dump: $auth_dados"; exit 1; }

# Estrago proposital antes de restaurar: a restauração precisa trazer o estado do dump.
psql_local -q -c "set session_replication_role = replica; delete from public.pagamento_cota; delete from public.pagamento;"
[[ $(contar 'select count(*) from public.pagamento') == 0 ]]

bash scripts/lancamento/restaurar_local.sh "$arquivo" | tee "$tmp/restaurar_saida"
grep -q '^RESTAURACAO OK$' "$tmp/restaurar_saida"
digital >"$tmp/depois"
if ! diff "$tmp/antes" "$tmp/depois"; then echo 'FALHA: dados restaurados diferem do dump'; exit 1; fi
[[ $(contar "select count(*) from public.pagamento where estado = 'confirmado'") == 1 ]]
[[ $(contar 'select count(*) from public.evento_auditoria') == "$eventos" ]]
[[ $(contar 'select count(*) from public.perfil') == $(contar 'select count(*) from auth.users') ]]
echo "OK: $(wc -l <"$tmp/antes") tabelas iguais, $eventos eventos de auditoria, cadeia íntegra"
echo 'BACKUP INTEGRACAO OK'
