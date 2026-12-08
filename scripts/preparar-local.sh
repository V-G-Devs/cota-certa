#!/usr/bin/env bash
# PGX-409: prepara o Supabase LOCAL para os despachos do Postgres às Edge Functions
# (montagem F08, carimbo F10, resultado F11, rateio F12, avisos F14, reconciliação F16).
#
# 1. Gera tokens de TESTE (ou reaproveita os do arquivo) e grava em $ARQUIVO_ENV, fora do git:
#    TOKEN_SERVICO, TOKEN_TAREFAS e TAREFAS_TOKEN.
# 2. Grava no Vault do banco local url_funcoes (kong local), token_servico e token_tarefas.
#
# Depois: supabase functions serve --env-file supabase/functions/.env.local
# Só fala com o banco local (127.0.0.1:54322 ou o container supabase_db_<projeto>); nunca
# use valores de produção aqui. Os de produção ficam no Infisical (D-17).
set -euo pipefail
raiz=$(cd "$(dirname "$0")/.." && pwd)
arquivo=${ARQUIVO_ENV:-$raiz/supabase/functions/.env.local}
projeto=$(sed -n 's/^ *"project_id": *"\([^"]*\)".*/\1/p' "$raiz/supabase/config.jsonc" | head -1)
url_funcoes="http://supabase_kong_${projeto}:8000/functions/v1"
DB='host=127.0.0.1 port=54322 dbname=postgres user=postgres'
unset PGSERVICE PGHOST PGHOSTADDR PGPORT PGDATABASE PGUSER

sql() { # psql local; sem psql instalado, o do próprio container do banco local
  if command -v psql >/dev/null; then
    psql -X -w "$DB" -v ON_ERROR_STOP=1 -q "$@"
  else
    docker exec -i "supabase_db_${projeto}" psql -X -U postgres -d postgres -v ON_ERROR_STOP=1 -q "$@"
  fi
}

ler() { [[ -f $arquivo ]] && sed -n "s/^$1=//p" "$arquivo" | tr -d '\r' | head -1 || true; }
novo_token() { openssl rand -hex 32; }

token_servico=$(ler TOKEN_SERVICO); [[ -n $token_servico ]] || token_servico=$(novo_token)
token_tarefas=$(ler TOKEN_TAREFAS); [[ -n $token_tarefas ]] || token_tarefas=$(novo_token)

# Reescreve só as três chaves e mantém o resto do arquivo (ex.: VAPID do Infisical).
mkdir -p "$(dirname "$arquivo")"
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
if [[ -f $arquivo ]]; then grep -vE '^(TOKEN_SERVICO|TOKEN_TAREFAS|TAREFAS_TOKEN)=' "$arquivo" | tr -d '\r' >"$tmp" || true; fi
{
  cat "$tmp"
  echo "TOKEN_SERVICO=$token_servico"
  echo "TOKEN_TAREFAS=$token_tarefas"
  echo "TAREFAS_TOKEN=$token_tarefas"
} >"$arquivo"
chmod 600 "$arquivo" 2>/dev/null || true

gravar() { # nome, valor: atualiza se existe, cria se não
  sql -v nome="$1" -v valor="$2" <<'SQL' >/dev/null
select vault.update_secret(id, :'valor') from vault.secrets where name = :'nome';
select vault.create_secret(:'valor', :'nome') where not exists (select 1 from vault.secrets where name = :'nome');
SQL
}
gravar url_funcoes "$url_funcoes"
gravar token_servico "$token_servico"
gravar token_tarefas "$token_tarefas"

echo "Vault local: url_funcoes=$url_funcoes, token_servico e token_tarefas gravados."
echo "Edge local: supabase functions serve --env-file ${arquivo#"$raiz"/}"
