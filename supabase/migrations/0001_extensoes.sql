-- F00: extensões base. pgcrypto dá extensions.digest(text, 'sha256') para o selo (F08);
-- pg_cron agenda fechamento, selo e lembretes.
create extension if not exists pgcrypto with schema extensions;
create extension if not exists pg_cron with schema pg_catalog;
grant usage on schema cron to postgres;
