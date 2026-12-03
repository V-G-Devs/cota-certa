-- F02.9: comandos idempotentes por ator, escopo e chave (04, introdução).
-- As RPCs das fases seguintes chamam executar_idempotente; na repetição devolvem resultado_comando.

create table public.comando_idempotente (
  id bigint generated always as identity primary key,
  ator_ref uuid null,                    -- perfil.id da sessão; null para serviço
  escopo text not null,
  chave text not null check (char_length(chave) between 8 and 200),
  entrada_hash bytea null,
  resultado jsonb null,
  criado_em timestamptz not null default now(),
  constraint comando_idempotente_unico unique nulls not distinct (ator_ref, escopo, chave)
);

-- RLS ligada e nenhuma política: acesso só pelas funções.
alter table public.comando_idempotente enable row level security;
revoke all on public.comando_idempotente from public, anon, authenticated;

-- perfil.id da sessão, ou null sem sessão (serviço).
create function interno.ator_comando()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    return null;
  end if;
  return interno.perfil_atual();
end;
$$;

-- true na primeira vez; false nas repetições. Com p_entrada, repetição com entrada diferente
-- (sha256 do JCS) → idempotencia_conflito. Concorrência: insert … on conflict do nothing espera a
-- transação concorrente e a releitura decide.
create function public.executar_idempotente(p_chave text, p_escopo text, p_entrada jsonb)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_ator uuid := interno.ator_comando();
  v_hash bytea := case when p_entrada is null then null
                       else extensions.digest(pg_catalog.convert_to(interno.jcs(p_entrada), 'UTF8'), 'sha256') end;
  v_id bigint;
  v_hash_gravado bytea;
begin
  insert into public.comando_idempotente (ator_ref, escopo, chave, entrada_hash)
  values (v_ator, p_escopo, p_chave, v_hash)
  on conflict (ator_ref, escopo, chave) do nothing
  returning id into v_id;
  if v_id is not null then
    return true;
  end if;

  select c.entrada_hash into v_hash_gravado
    from public.comando_idempotente c
   where c.ator_ref is not distinct from v_ator and c.escopo = p_escopo and c.chave = p_chave;
  if v_hash_gravado is distinct from v_hash then
    perform interno.falhar('idempotencia_conflito');
  end if;
  return false;
end;
$$;

create function public.executar_idempotente(p_chave text, p_escopo text)
returns boolean
language sql
security definer
set search_path = ''
as $$
  select public.executar_idempotente(p_chave, p_escopo, null::jsonb);
$$;

create function interno.gravar_resultado_comando(p_chave text, p_escopo text, p_resultado jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_ator uuid := interno.ator_comando();
begin
  update public.comando_idempotente c
     set resultado = p_resultado
   where c.ator_ref is not distinct from v_ator and c.escopo = p_escopo and c.chave = p_chave;
  if not found then
    perform interno.falhar('comando_inexistente');
  end if;
end;
$$;

create function interno.resultado_comando(p_chave text, p_escopo text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select c.resultado
    from public.comando_idempotente c
   where c.ator_ref is not distinct from interno.ator_comando() and c.escopo = p_escopo and c.chave = p_chave;
$$;

revoke execute on function public.executar_idempotente(text, text), public.executar_idempotente(text, text, jsonb)
  from public, anon, authenticated;
revoke execute on function interno.ator_comando(), interno.gravar_resultado_comando(text, text, jsonb),
  interno.resultado_comando(text, text) from public, anon, authenticated;
