-- F02.3: perfil com mapeamento removível para auth.users (04, fluxo 2) e ator da sessão.

create table public.perfil (
  id uuid primary key default gen_random_uuid(),
  auth_id uuid null unique references auth.users(id) on delete set null,
  nome text null,
  nome_curto text null,
  verificado_em timestamptz null,
  status text not null default 'ativo' check (status in ('ativo', 'exclusao_solicitada', 'excluido')),
  revisao int not null default 1,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now()
);

comment on table public.perfil is 'Conta do app. auth_id é removível: a exclusão de conta zera o vínculo com auth.users.';

alter table public.perfil enable row level security;

revoke all on public.perfil from anon, authenticated;
grant select on public.perfil to authenticated;

create policy perfil_proprio on public.perfil
  for select to authenticated
  using (auth_id = auth.uid());

-- Grava atualizado_em em toda alteração (reusado pelas tabelas seguintes).
create function interno.tocar_atualizado_em()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.atualizado_em := pg_catalog.now();
  return new;
end;
$$;

revoke execute on function interno.tocar_atualizado_em() from public, anon, authenticated;

create trigger perfil_atualizado_em
  before update on public.perfil
  for each row execute function interno.tocar_atualizado_em();

-- perfil.id do usuário da sessão; nao_autenticado sem sessão, perfil_inexistente sem linha.
create function interno.perfil_atual()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_auth uuid := auth.uid();
  v_perfil uuid;
begin
  if v_auth is null then
    perform interno.falhar('nao_autenticado');
  end if;
  select p.id into v_perfil from public.perfil p where p.auth_id = v_auth;
  if v_perfil is null then
    perform interno.falhar('perfil_inexistente');
  end if;
  return v_perfil;
end;
$$;

revoke execute on function interno.perfil_atual() from public, anon, authenticated;
