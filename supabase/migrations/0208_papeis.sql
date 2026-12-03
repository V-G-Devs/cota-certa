-- F02.7: trava do bolão, checagem de papel, equipe (reconciliação, itens 7 e 28) e gancho de
-- suspensão (item 9).

-- ---------------------------------------------------------------------------------------------
-- Equipe. Concessão nesta fase só pelo dono (postgres) por SQL; RPCs com auditoria na F15.

create table public.equipe_papel (
  id bigint generated always as identity primary key,
  perfil_id uuid not null references public.perfil(id) on delete restrict,
  papel text not null check (papel in ('resultado', 'triagem', 'moderacao', 'suporte', 'configuracao', 'auditoria', 'privacidade')),
  ativo boolean not null default true,
  db_role text null,                     -- login Postgres próprio da pessoa, membro de cota_equipe
  concedido_por uuid null references public.perfil(id) on delete restrict,
  concedido_em timestamptz not null default now(),
  revogado_em timestamptz null,
  motivo text null,
  constraint equipe_papel_ativo_revogado_check check (ativo = (revogado_em is null)),
  -- um login de banco, um perfil
  constraint equipe_papel_um_login_um_perfil
    exclude using gist (db_role with =, perfil_id with <>) where (db_role is not null)
);

create unique index equipe_papel_vigente_idx on public.equipe_papel (perfil_id, papel) where ativo;

-- RLS sem nenhuma política: fechada ao cliente (Review Focus 6). Fora do Realtime.
alter table public.equipe_papel enable row level security;
revoke all on public.equipe_papel from public, anon, authenticated;
-- Nem a Edge concede papel de equipe por DML: concessão pelo dono agora, RPC auditada na F15.
revoke insert, update, delete, truncate on public.equipe_papel from service_role;

-- Verdadeiro quando o login da sessão (session_user, não current_user — que é o dono dentro de
-- security definer) herda cota_equipe e tem papel vigente em equipe_papel.
create function interno.eh_equipe()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.pg_has_role(session_user, 'cota_equipe', 'USAGE')
     and exists (select 1 from public.equipe_papel e
                  where e.db_role = session_user::text and e.ativo and e.revogado_em is null);
$$;

create function interno.validar_papel_equipe(p_papel text)
returns void
language plpgsql
immutable
set search_path = ''
as $$
begin
  if p_papel is null or p_papel <> all (array['resultado', 'triagem', 'moderacao', 'suporte', 'configuracao', 'auditoria', 'privacidade']) then
    perform interno.falhar('papel_invalido', coalesce(p_papel, 'null'));
  end if;
end;
$$;

-- Caminho SQL: a pessoa da equipe usa o próprio login (D-13.17, D-13.18).
create function interno.exigir_papel_equipe(p_papel text)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform interno.validar_papel_equipe(p_papel);
  if not (pg_catalog.pg_has_role(session_user, 'cota_equipe', 'USAGE')
          and exists (select 1 from public.equipe_papel e
                       where e.db_role = session_user::text and e.papel = p_papel
                         and e.ativo and e.revogado_em is null)) then
    perform interno.falhar('sem_permissao', 'equipe: ' || p_papel);
  end if;
end;
$$;

-- Caminho do painel: a Edge tira o operador do JWT e passa p_operador_id.
create function interno.exigir_papel_equipe(p_operador_id uuid, p_papel text)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform interno.validar_papel_equipe(p_papel);
  if not exists (select 1 from public.equipe_papel e
                  where e.perfil_id = p_operador_id and e.papel = p_papel
                    and e.ativo and e.revogado_em is null) then
    perform interno.falhar('sem_permissao', 'equipe: ' || p_papel);
  end if;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Papéis no bolão.

-- Usada pelas políticas de RLS (roda com os privilégios de quem consulta; por isso é a única
-- função de interno com EXECUTE para authenticated — Review Focus 7). Sem sessão → falso.
create function interno.tem_papel(p_bolao_id uuid, p_papeis text[])
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_auth uuid := auth.uid();
begin
  if 'equipe' = any (p_papeis) and interno.eh_equipe() then
    return true;
  end if;
  if v_auth is null then
    return false;
  end if;
  return exists (
    select 1
      from public.bolao_papel bp
      join public.perfil p on p.id = bp.perfil_id
     where p.auth_id = v_auth
       and bp.bolao_id = p_bolao_id
       and bp.ativo
       and bp.papel = any (p_papeis));
end;
$$;

-- Trava a linha do bolão (toda transição de estado começa por aqui; 01 §3).
create function public.travar_bolao(p_bolao_id uuid)
returns public.bolao
language plpgsql
security definer
set search_path = ''
as $$
declare v public.bolao;
begin
  select b.* into v from public.bolao b where b.id = p_bolao_id for update;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;
  return v;
end;
$$;

create function public.exigir_papel(p_bolao_id uuid, p_papeis text[])
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if p_papeis is null or pg_catalog.cardinality(p_papeis) = 0
     or exists (select 1 from pg_catalog.unnest(p_papeis) x(papel)
                 where x.papel is null or x.papel <> all (array['organizador', 'coorganizador', 'participante', 'equipe'])) then
    perform interno.falhar('papel_invalido', pg_catalog.array_to_string(p_papeis, ','));
  end if;
  if not exists (select 1 from public.bolao b where b.id = p_bolao_id) then
    perform interno.falhar('bolao_inexistente');
  end if;
  if 'equipe' = any (p_papeis) and interno.eh_equipe() then
    return;
  end if;
  if auth.uid() is null then
    perform interno.falhar('nao_autenticado');
  end if;
  if not interno.tem_papel(p_bolao_id, p_papeis) then
    perform interno.falhar('sem_permissao');
  end if;
end;
$$;

-- Gancho de suspensão: corpo vazio até a F15, que só troca o corpo (mesma assinatura).
-- F04, F05 e F06 já o chamam em criar (p_bolao_id nulo), publicar, reservar e entrar na fila.
create function interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  null;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Políticas: bolao passa a usar tem_papel; organizador vê todos os papéis do bolão.

drop policy bolao_membro on public.bolao;
create policy bolao_membro on public.bolao
  for select to authenticated
  using (interno.tem_papel(id, array['organizador', 'coorganizador', 'participante']));

create policy bolao_papel_organizador on public.bolao_papel
  for select to authenticated
  using (interno.tem_papel(bolao_id, array['organizador']));

-- ---------------------------------------------------------------------------------------------
-- Privilégios.

revoke execute on function public.travar_bolao(uuid), public.exigir_papel(uuid, text[]) from public, anon, authenticated;
revoke execute on function interno.eh_equipe(), interno.validar_papel_equipe(text), interno.exigir_papel_equipe(text),
  interno.exigir_papel_equipe(uuid, text), interno.tem_papel(uuid, text[]), interno.exigir_sem_suspensao(uuid, uuid)
  from public, anon, authenticated;
grant execute on function interno.tem_papel(uuid, text[]) to authenticated;
grant execute on function interno.eh_equipe(), interno.exigir_papel_equipe(text) to cota_equipe;
grant execute on function interno.exigir_papel_equipe(uuid, text) to service_role;
