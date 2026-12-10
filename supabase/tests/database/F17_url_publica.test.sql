begin;
select plan(3);

-- Sem o nome no Vault, a URL padrao continua sendo a de producao.
delete from vault.secrets where name = 'url_publica';
select is(interno.url_publica(), 'https://cotacerta.app', 'sem Vault usa cotacerta.app');

-- O ensaio grava a propria URL no Vault; app.url_publica nao pode ser definido no Supabase hospedado.
select vault.create_secret('https://cota-certa-ensaio.pages.dev', 'url_publica');
select is(interno.url_publica(), 'https://cota-certa-ensaio.pages.dev', 'le url_publica do Vault');

select vault.update_secret((select id from vault.secrets where name = 'url_publica'), '');
select is(interno.url_publica(), 'https://cotacerta.app', 'valor vazio no Vault usa cotacerta.app');

select * from finish();
rollback;
