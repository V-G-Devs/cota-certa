-- F15.1 (antecipada): trilha da equipe (`auditoria_equipe`, append-only, encadeada por hash e separada
-- da cadeia pública do bolão), identificação do operador e concessão/revogação auditada de papéis.
-- Usa `equipe_papel`, `cota_equipe`, `interno.exigir_papel_equipe` (as duas formas) da F02: não recria.
-- Logins da equipe (`create role eq_<apelido> login in role cota_equipe`) só pelo runbook
-- supabase/equipe/README.md, nunca em migração.
-- A trilha guarda só referências opacas: nada de telefone, CPF, chave Pix, relato de denúncia ou nome.

create table public.auditoria_equipe (
  seq bigint primary key check (seq > 0),
  operador_id uuid null,                  -- perfil.id do operador; nulo = sistema, membro ou bootstrap do dono
  papel text not null check (papel ~ '^[a-z][a-z0-9_]*$'),
  acao text not null check (acao ~ '^[a-z][a-z0-9_]*$'),
  escopo text not null check (char_length(escopo) between 1 and 100),
  alvo_ref uuid null,
  motivo text null check (char_length(motivo) <= 500),
  resultado text not null check (resultado ~ '^[a-z][a-z0-9_]*$'),
  ocorrido_em timestamptz not null,
  hash_anterior bytea not null check (octet_length(hash_anterior) = 32),
  hash bytea not null check (octet_length(hash) = 32)
);

create index auditoria_equipe_operador_idx on public.auditoria_equipe (operador_id, seq);
create index auditoria_equipe_alvo_idx on public.auditoria_equipe (alvo_ref, seq) where alvo_ref is not null;

-- Append-only: nem o dono altera (mesmo gatilho da cadeia do bolão, F02).
create trigger auditoria_equipe_imutavel
  before update or delete on public.auditoria_equipe
  for each row execute function interno.auditoria_imutavel();
create trigger auditoria_equipe_sem_truncate
  before truncate on public.auditoria_equipe
  for each statement execute function interno.auditoria_imutavel();

-- Fechada a todos os papéis de aplicação; leitura futura só por RPC auditada (ler_auditoria_equipe).
alter table public.auditoria_equipe enable row level security;
revoke all on public.auditoria_equipe from public, anon, authenticated, service_role, cota_equipe;

-- ---------------------------------------------------------------------------------------------
-- Cadeia: hash = sha256(hash_anterior || utf8(jcs(linha sem hash))); primeiro anterior = 32 bytes zero.

create function interno.auditoria_equipe_canonica(p_seq bigint, p_operador uuid, p_papel text, p_acao text,
  p_escopo text, p_alvo_ref uuid, p_motivo text, p_resultado text, p_ocorrido_em timestamptz)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select interno.jcs(pg_catalog.jsonb_build_object(
    'acao', p_acao,
    'alvo_ref', pg_catalog.lower(p_alvo_ref::text),
    'escopo', p_escopo,
    'motivo', p_motivo,
    'ocorrido_em', pg_catalog.to_char(p_ocorrido_em at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
    'operador_id', pg_catalog.lower(p_operador::text),
    'papel', p_papel,
    'resultado', p_resultado,
    'seq', p_seq,
    'v', 'auditoria-equipe-v1'));
$$;

create function interno.registrar_auditoria_equipe(p_operador uuid, p_papel text, p_acao text, p_escopo text,
  p_alvo_ref uuid, p_motivo text, p_resultado text)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_seq bigint;
  v_anterior bytea;
  v_quando timestamptz := pg_catalog.date_trunc('second', pg_catalog.now());
begin
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('auditoria_equipe'));
  select a.seq, a.hash into v_seq, v_anterior
    from public.auditoria_equipe a
   order by a.seq desc
   limit 1;
  v_seq := coalesce(v_seq, 0) + 1;
  v_anterior := coalesce(v_anterior, pg_catalog.decode(pg_catalog.repeat('00', 32), 'hex'));
  insert into public.auditoria_equipe (seq, operador_id, papel, acao, escopo, alvo_ref, motivo, resultado, ocorrido_em,
    hash_anterior, hash)
  values (v_seq, p_operador, p_papel, p_acao, p_escopo, p_alvo_ref, p_motivo, p_resultado, v_quando, v_anterior,
    extensions.digest(v_anterior || pg_catalog.convert_to(interno.auditoria_equipe_canonica(v_seq, p_operador, p_papel,
      p_acao, p_escopo, p_alvo_ref, p_motivo, p_resultado, v_quando), 'UTF8'), 'sha256'));
  return v_seq;
end;
$$;

-- Primeiro seq em que a trilha quebra (seq faltando, elo errado ou hash recalculado diferente); null se íntegra.
create function interno.primeira_quebra_auditoria_equipe()
returns bigint
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r record;
  v_esperado bigint := 1;
  v_anterior bytea := pg_catalog.decode(pg_catalog.repeat('00', 32), 'hex');
begin
  for r in select a.* from public.auditoria_equipe a order by a.seq loop
    if r.seq <> v_esperado then
      return v_esperado;
    end if;
    if r.hash_anterior <> v_anterior
       or r.hash <> extensions.digest(r.hash_anterior || pg_catalog.convert_to(interno.auditoria_equipe_canonica(r.seq,
            r.operador_id, r.papel, r.acao, r.escopo, r.alvo_ref, r.motivo, r.resultado, r.ocorrido_em), 'UTF8'), 'sha256') then
      return r.seq;
    end if;
    v_anterior := r.hash;
    v_esperado := v_esperado + 1;
  end loop;
  return null;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Operador.

-- Caminho SQL (suspensão, configuração, exportação, papéis): perfil do login da sessão com o papel
-- vigente. session_user, não current_user (que é o dono dentro de security definer).
create function public.operador_sql(p_papel text)
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_perfil uuid;
begin
  perform interno.exigir_papel_equipe(p_papel);       -- sem_permissao / papel_invalido
  select e.perfil_id into v_perfil
    from public.equipe_papel e
   where e.db_role = session_user::text and e.papel = p_papel and e.ativo and e.revogado_em is null
   limit 1;
  if v_perfil is null then
    perform interno.falhar('sem_permissao', 'equipe: ' || p_papel);
  end if;
  return v_perfil;
end;
$$;

-- Operador não tria, suspende nem consulta bolão em que tem papel (organizador, co-organizador,
-- participante) ou cadastro de participante (tabela da F05, resolvida na chamada).
create function interno.exigir_sem_conflito(p_operador uuid, p_bolao_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_participa boolean := false;
begin
  if exists (select 1 from public.bolao b where b.id = p_bolao_id and b.organizador_id = p_operador)
     or exists (select 1 from public.bolao_papel bp
                 where bp.bolao_id = p_bolao_id and bp.perfil_id = p_operador and bp.ativo) then
    perform interno.falhar('conflito_interesse');
  end if;
  if pg_catalog.to_regclass('public.participante') is not null then
    execute pg_catalog.format('select exists (select 1 from %s p where p.bolao_id = $1 and p.perfil_id = $2)',
                              pg_catalog.to_regclass('public.participante'))
      into v_participa using p_bolao_id, p_operador;
    if v_participa then
      perform interno.falhar('conflito_interesse');
    end if;
  end if;
end;
$$;

-- Quem concede/revoga: operador com papel `auditoria` pelo próprio login; ou, no bootstrap (nenhum
-- papel `auditoria` vigente), o dono (`postgres`) ou superusuário. Devolve o operador (null no bootstrap).
create function interno.operador_de_papeis()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.equipe_papel e where e.papel = 'auditoria' and e.ativo and e.revogado_em is null) then
    if session_user::text = 'postgres'
       or coalesce((select r.rolsuper from pg_catalog.pg_roles r where r.rolname = session_user::text), false) then
      return null;
    end if;
    perform interno.falhar('sem_permissao', 'equipe: auditoria');
  end if;
  return public.operador_sql('auditoria');
end;
$$;

create function interno.conceder_papel_equipe(p_perfil_id uuid, p_papeis text[], p_db_role text, p_motivo text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_operador uuid;
  v_papel text;
begin
  -- trava antes de resolver o operador: uma revogação concorrente do auditor é vista
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('equipe_papel'));
  v_operador := interno.operador_de_papeis();
  if p_papeis is null or pg_catalog.cardinality(p_papeis) = 0 then
    perform interno.falhar('papel_invalido', 'vazio');
  end if;
  foreach v_papel in array p_papeis loop
    perform interno.validar_papel_equipe(v_papel);
  end loop;
  if p_motivo is null or pg_catalog.btrim(p_motivo) = '' then
    perform interno.falhar('motivo_obrigatorio');
  end if;
  if not exists (select 1 from public.perfil p where p.id = p_perfil_id) then
    perform interno.falhar('perfil_inexistente');
  end if;
  if v_operador is not null and v_operador = p_perfil_id then
    perform interno.falhar('sem_permissao', 'auto_concessao');
  end if;
  if p_db_role is not null and not exists (
       select 1 from pg_catalog.pg_roles r
        where r.rolname = p_db_role and r.rolcanlogin
          and pg_catalog.pg_has_role(r.oid, 'cota_equipe', 'MEMBER')) then
    perform interno.falhar('login_equipe_invalido');
  end if;

  foreach v_papel in array p_papeis loop
    if not exists (select 1 from public.equipe_papel e
                    where e.perfil_id = p_perfil_id and e.papel = v_papel and e.ativo) then
      insert into public.equipe_papel (perfil_id, papel, ativo, db_role, concedido_por, motivo)
      values (p_perfil_id, v_papel, true, p_db_role, v_operador, p_motivo);
      perform interno.registrar_auditoria_equipe(v_operador, case when v_operador is null then 'dono' else 'auditoria' end,
        'papel_equipe_concedido', 'equipe:' || v_papel, p_perfil_id, p_motivo, 'ok');
    end if;
  end loop;
end;
$$;

create function interno.revogar_papel_equipe(p_perfil_id uuid, p_papel text, p_motivo text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_operador uuid;
begin
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('equipe_papel'));
  v_operador := interno.operador_de_papeis();
  perform interno.validar_papel_equipe(p_papel);
  if p_motivo is null or pg_catalog.btrim(p_motivo) = '' then
    perform interno.falhar('motivo_obrigatorio');
  end if;
  update public.equipe_papel e
     set ativo = false, revogado_em = pg_catalog.now(), motivo = p_motivo
   where e.perfil_id = p_perfil_id and e.papel = p_papel and e.ativo;
  if not found then
    perform interno.falhar('papel_equipe_inexistente');
  end if;
  perform interno.registrar_auditoria_equipe(v_operador, case when v_operador is null then 'dono' else 'auditoria' end,
    'papel_equipe_revogado', 'equipe:' || p_papel, p_perfil_id, p_motivo, 'ok');
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Privilégios: nada para o cliente nem para a Edge. A equipe chama pelo SQL com o próprio login
-- (cota_equipe) só operador_sql e as RPCs de papéis; a trilha só é gravada pelas RPCs (dono).

revoke execute on function interno.auditoria_equipe_canonica(bigint, uuid, text, text, text, uuid, text, text, timestamptz),
  interno.registrar_auditoria_equipe(uuid, text, text, text, uuid, text, text),
  interno.primeira_quebra_auditoria_equipe(),
  public.operador_sql(text),
  interno.exigir_sem_conflito(uuid, uuid),
  interno.operador_de_papeis(),
  interno.conceder_papel_equipe(uuid, text[], text, text),
  interno.revogar_papel_equipe(uuid, text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.operador_sql(text),
  interno.conceder_papel_equipe(uuid, text[], text, text),
  interno.revogar_papel_equipe(uuid, text, text)
  to cota_equipe;
