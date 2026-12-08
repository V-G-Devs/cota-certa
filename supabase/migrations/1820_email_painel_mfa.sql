-- PGX-411: o painel exige TOTP (aal2), e o GoTrue usa auth.users.email como nome da conta no
-- autenticador. Como o app entra só por SMS, o cadastro do fator falhava com HTTP 500
-- ("AccountName must be set"). Ao ganhar um papel da equipe, o operador sem e-mail recebe um
-- e-mail sintético do painel. Ele fica sem confirmação e o login por e-mail continua desligado.

create function interno.preencher_email_painel()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update auth.users u
     set email = 'painel-' || u.id::text || '@cotacerta.app'
    from public.perfil p
   where p.id = new.perfil_id
     and u.id = p.auth_id
     and u.email is null;
  return new;
end;
$$;

revoke all on function interno.preencher_email_painel() from public;

create trigger equipe_papel_email_painel
after insert on public.equipe_papel
for each row execute function interno.preencher_email_painel();

-- Operadores que já tinham papel antes desta migração.
update auth.users u
   set email = 'painel-' || u.id::text || '@cotacerta.app'
  from public.perfil p
 where u.id = p.auth_id
   and u.email is null
   and exists (select 1 from public.equipe_papel e where e.perfil_id = p.id and e.ativo);
