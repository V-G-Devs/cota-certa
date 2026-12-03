-- F03.2: todo usuário novo do Auth ganha um perfil; a confirmação do telefone é copiada para ele.

create function interno.sincronizar_perfil_auth()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    insert into public.perfil (auth_id, verificado_em)
    values (new.id, new.phone_confirmed_at)
    on conflict (auth_id) do nothing;
  elsif new.phone_confirmed_at is distinct from old.phone_confirmed_at then
    update public.perfil p set verificado_em = new.phone_confirmed_at where p.auth_id = new.id;
  end if;
  return null;
end;
$$;

alter function interno.sincronizar_perfil_auth() owner to postgres;

create trigger cota_certa_sincronizar_perfil
  after insert or update of phone_confirmed_at on auth.users
  for each row execute function interno.sincronizar_perfil_auth();

-- Primeiro nome + inicial do último + "."; uma palavra fica como está; até 20 caracteres.
create function interno.nome_curto_de(p_nome text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_partes text[] := pg_catalog.regexp_split_to_array(pg_catalog.btrim(coalesce(p_nome, '')), '\s+');
  v_primeiro text := v_partes[1];
  v_n int := pg_catalog.cardinality(v_partes);
  v_inicial text;
begin
  if v_primeiro is null or v_primeiro = '' then
    return null;
  end if;
  if v_n = 1 then
    return pg_catalog.left(v_primeiro, 20);
  end if;
  v_inicial := ' ' || pg_catalog.upper(pg_catalog.left(v_partes[v_n], 1)) || '.';
  return pg_catalog.left(v_primeiro, 20 - pg_catalog.char_length(v_inicial)) || v_inicial;
end;
$$;

revoke execute on function interno.sincronizar_perfil_auth(), interno.nome_curto_de(text)
  from public, anon, authenticated;
