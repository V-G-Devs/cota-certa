-- Cria o login Postgres próprio de uma pessoa da equipe (runbook: supabase/equipe/README.md, passo 2).
-- Uso (como dono): psql "$URL_DO_BANCO_COMO_DONO" -v login=eq_bia -f supabase/equipe/criar_membro.sql
-- Sem senha aqui: depois rode `\password eq_bia` no psql (a senha é digitada, nunca gravada em arquivo).
-- Os papéis (triagem, moderacao, …) são concedidos à parte por interno.conceder_papel_equipe (passo 3).
\set ON_ERROR_STOP on
select :'login' ~ '^eq_[a-z][a-z0-9_]{1,40}$' as login_valido \gset
\if :login_valido
  create role :"login" login in role cota_equipe;
  \echo 'Login criado. Agora defina a senha com: \\password' :login
\else
  \echo 'Login inválido: use eq_<apelido> (minúsculas, números e _).'
  \quit
\endif
