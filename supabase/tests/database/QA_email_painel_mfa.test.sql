-- PGX-411: o GoTrue só cadastra o TOTP se auth.users.email estiver preenchido, e o app entra só por SMS.
-- Ao ganhar um papel da equipe, o operador recebe um e-mail sintético do painel (sem confirmação).
begin;
\ir _apoio/F15_cenarios.psql
select plan(5);

select is((select u.email::text from auth.users u join public.perfil p on p.auth_id = u.id where p.id = :'bia'),
  null, 'antes da concessão: operador só com telefone');

select interno.conceder_papel_equipe(:'bia', array['triagem'], 'eq_bia', 'entrada na triagem');
select is((select u.email::text from auth.users u join public.perfil p on p.auth_id = u.id where p.id = :'bia'),
  'painel-' || (select auth_id from public.perfil where id = :'bia') || '@cotacerta.app',
  'concessão preenche o e-mail sintético do painel');
select ok((select u.email_confirmed_at is null from auth.users u join public.perfil p on p.auth_id = u.id where p.id = :'bia'),
  'e-mail sintético fica sem confirmação');

update auth.users set email = 'zeca@exemplo.test' where id = (select auth_id from public.perfil where id = :'zeca');
select interno.conceder_papel_equipe(:'zeca', array['suporte'], null, 'painel');
select is((select u.email::text from auth.users u join public.perfil p on p.auth_id = u.id where p.id = :'zeca'),
  'zeca@exemplo.test', 'e-mail existente não é sobrescrito');

select is((select u.email::text from auth.users u join public.perfil p on p.auth_id = u.id where p.id = :'bruno'),
  null, 'quem não é da equipe continua sem e-mail');

select * from finish();
rollback;
