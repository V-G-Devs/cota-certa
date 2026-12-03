#!/usr/bin/env bash
# F15.1 (integração) — operador da equipe com login próprio (session_user = eq_*): operador_sql,
# concessão e revogação de papéis auditadas, e o que o login NÃO alcança.
# Como em equipe_login.sh (F02.7): o pgTAP roda como `postgres`, que no Supabase não é superusuário e
# não pode `set session authorization`; aqui conectamos de verdade com logins de teste.
# Roda contra o banco local (container do `supabase start`), conexão local `trust`, sem senha.
# Cria e apaga os logins e as linhas de teste (a trilha auditoria_equipe é append-only: as linhas de
# teste ficam no banco local descartável; o CI recria o banco a cada execução).
# Uso: bash supabase/tests/sessao/F15_equipe_login.sh
set -euo pipefail
CONTAINER="${CONTAINER:-supabase_db_cota-certa}"
GAVA=eq_f15_gava_teste
BIA=eq_f15_bia_teste
FONE_G=+5569999998851
FONE_B=+5569999998852

psql_como() { docker exec -i "$CONTAINER" psql -X -q -At -v ON_ERROR_STOP=1 -h 127.0.0.1 -U "$1" -d postgres; }

limpar() {
  docker exec -i "$CONTAINER" psql -X -q -U postgres -d postgres >/dev/null 2>&1 <<SQL || true
delete from public.ocorrencia_privado where ocorrencia_id in (select o.id from public.ocorrencia o where o.tipo = 'denuncia_outro' and o.origem = 'sistema' and o.bolao_id is null);
delete from public.ocorrencia where tipo = 'denuncia_outro' and origem = 'sistema' and bolao_id is null;
delete from public.bolao where nome = 'Bolão F15 Login Teste';
delete from public.equipe_papel where perfil_id in (select p.id from public.perfil p join auth.users u on u.id = p.auth_id where u.phone in ('$FONE_G', '$FONE_B'));
delete from public.perfil where auth_id in (select id from auth.users where phone in ('$FONE_G', '$FONE_B'));
delete from auth.users where phone in ('$FONE_G', '$FONE_B');
drop role if exists $GAVA;
drop role if exists $BIA;
SQL
}
trap limpar EXIT
limpar

# bootstrap só vale sem nenhum papel auditoria vigente: o script exige banco recém-resetado nesse ponto
vigentes=$(echo "select count(*) from public.equipe_papel where papel = 'auditoria' and ativo;" | psql_como postgres)
if [[ "$vigentes" != "0" ]]; then echo "FALHOU: já existe papel auditoria vigente (rode depois de supabase db reset)"; exit 1; fi

psql_como postgres >/dev/null <<SQL
create role $GAVA login in role cota_equipe;
create role $BIA login in role cota_equipe;
insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at) values
  (gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$FONE_G', now(), now(), now()),
  (gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$FONE_B', now(), now(), now());
insert into public.perfil (auth_id, nome) select id, 'Equipe Teste' from auth.users where phone in ('$FONE_G', '$FONE_B')
  on conflict (auth_id) do update set nome = excluded.nome;
select interno.conceder_papel_equipe((select p.id from public.perfil p join auth.users u on u.id = p.auth_id where u.phone = '$FONE_G'),
  array['auditoria','moderacao'], '$GAVA', 'bootstrap do teste');
SQL
PG=$(echo "select p.id from public.perfil p join auth.users u on u.id = p.auth_id where u.phone = '$FONE_G';" | psql_como postgres)
PB=$(echo "select p.id from public.perfil p join auth.users u on u.id = p.auth_id where u.phone = '$FONE_B';" | psql_como postgres)

falhas=0
confere() { # descrição, esperado, obtido
  if [[ "$2" == "$3" ]]; then echo "ok - $1"; else echo "not ok - $1 (esperado '$2', obtido '$3')"; falhas=$((falhas + 1)); fi
}
erro() { # login, sql → primeira linha de ERROR
  echo "$2" | psql_como "$1" 2>&1 | grep -m1 -o 'ERROR:  [a-z_ ]*' || true
}

confere "operador_sql identifica o operador pelo login" "$PG" "$(echo "select public.operador_sql('moderacao');" | psql_como $GAVA)"
confere "operador_sql sem o papel → sem_permissao" "ERROR:  sem_permissao" "$(erro $GAVA "select public.operador_sql('configuracao');")"
confere "login sem papel nenhum → sem_permissao" "ERROR:  sem_permissao" "$(erro $BIA "select public.operador_sql('triagem');")"

# operador com auditoria concede papel a outra pessoa; a trilha registra o operador
echo "select interno.conceder_papel_equipe('$PB', array['triagem'], '$BIA', 'entrada na triagem');" | psql_como $GAVA >/dev/null
confere "auditor concede triagem pelo login próprio" "$PB" "$(echo "select public.operador_sql('triagem');" | psql_como $BIA)"
confere "concessão auditada com o operador" "$PG|auditoria|papel_equipe_concedido|equipe:triagem|$PB" \
  "$(echo "select operador_id || '|' || papel || '|' || acao || '|' || escopo || '|' || alvo_ref from public.auditoria_equipe order by seq desc limit 1;" | psql_como postgres)"
confere "concedido_por grava o operador" "$PG" "$(echo "select concedido_por from public.equipe_papel where perfil_id = '$PB' and papel = 'triagem';" | psql_como postgres)"
confere "operador sem auditoria não concede" "ERROR:  sem_permissao" "$(erro $BIA "select interno.conceder_papel_equipe('$PB', array['suporte'], null, 'x');")"
confere "operador não concede papel a si mesmo" "ERROR:  sem_permissao" "$(erro $GAVA "select interno.conceder_papel_equipe('$PG', array['configuracao'], null, 'x');")"
confere "dono não concede depois do bootstrap" "ERROR:  sem_permissao" "$(erro postgres "select interno.conceder_papel_equipe('$PB', array['suporte'], null, 'x');")"

# o login da equipe não alcança tabelas nem funções internas
confere "login não lê auditoria_equipe direto" "1" "$(echo "select seq from public.auditoria_equipe;" | psql_como $GAVA 2>&1 | grep -c 'permission denied')"
confere "login não grava a trilha direto" "1" "$(echo "select interno.registrar_auditoria_equipe(null, 'x', 'y', 'z', null, null, 'ok');" | psql_como $GAVA 2>&1 | grep -c 'permission denied')"
confere "login não altera equipe_papel direto" "1" "$(echo "update public.equipe_papel set ativo = true;" | psql_como $GAVA 2>&1 | grep -c 'permission denied')"
confere "login não usa o caminho do painel" "1" "$(echo "select interno.exigir_papel_equipe('$PG'::uuid, 'auditoria');" | psql_como $GAVA 2>&1 | grep -c 'permission denied')"

# revisão: login da equipe abre ocorrência pelo caminho do sistema só com papel vigente, sem conflito,
# e a trilha grava o operador de verdade (não 'sistema')
echo "insert into public.bolao (organizador_id, concurso_id, nome) values ('$PB', (select id from public.concurso where modalidade = 'megasena' and numero = 0), 'Bolão F15 Login Teste');" | psql_como postgres >/dev/null
BOLAO=$(echo "select id from public.bolao where nome = 'Bolão F15 Login Teste';" | psql_como postgres)
OC=$(echo "select interno.abrir_ocorrencia_sistema(null, 'denuncia_outro', 'normal', '{}');" | psql_como $BIA)
confere "operador com papel abre ocorrência" "1" "$(echo "select count(*) from public.ocorrencia where id = '$OC';" | psql_como postgres)"
confere "abertura pela equipe grava o operador na trilha" "$PB|equipe|ocorrencia_aberta"   "$(echo "select operador_id || '|' || papel || '|' || acao from public.auditoria_equipe where alvo_ref = '$OC';" | psql_como postgres)"
confere "operador não abre ocorrência em bolão em que tem papel" "ERROR:  conflito_interesse"   "$(erro $BIA "select interno.abrir_ocorrencia_sistema('$BOLAO', 'alerta_montado', 'alta', '{}');")"
confere "operador sem auditoria não revoga" "ERROR:  sem_permissao" "$(erro $BIA "select interno.revogar_papel_equipe('$PG', 'moderacao', 'x');")"

# revogação pelo auditor
echo "select interno.revogar_papel_equipe('$PB', 'triagem', 'saiu da triagem');" | psql_como $GAVA >/dev/null
confere "papel revogado → sem_permissao" "ERROR:  sem_permissao" "$(erro $BIA "select public.operador_sql('triagem');")"
confere "login sem papel vigente não abre ocorrência" "ERROR:  sem_permissao" "$(erro $BIA "select interno.abrir_ocorrencia_sistema(null, 'alerta_montado', 'alta', '{}');")"
confere "revogação auditada" "$PG|papel_equipe_revogado" "$(echo "select operador_id || '|' || acao from public.auditoria_equipe order by seq desc limit 1;" | psql_como postgres)"
confere "cadeia da equipe íntegra" "" "$(echo "select interno.primeira_quebra_auditoria_equipe();" | psql_como postgres)"

if [[ $falhas -gt 0 ]]; then echo "FALHOU: $falhas"; exit 1; fi
echo "F15_equipe_login: tudo certo"
