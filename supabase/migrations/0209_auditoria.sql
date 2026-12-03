-- F02.8: auditoria encadeada por hash, append-only (01 §8.2; plano mestre, reconciliação item 4).
-- hash = sha256(hash_anterior || utf8(interno.evento_canonico(...))); primeiro anterior = 32 bytes zero.
-- Vetor de ouro: vetores/evento_auditoria_v1.json (F13 verifica em TS e Dart com a mesma fórmula).
-- ator_ref e dados_publicaveis só com referências opacas; nunca nome, telefone, CPF, chave Pix, e-mail.

create table public.evento_auditoria (
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  seq bigint not null,
  tipo text not null check (tipo ~ '^[a-z][a-z0-9_]*$'),
  ator_ref uuid null,
  ocorrido_em timestamptz not null,
  dados_publicaveis jsonb not null default '{}' check (jsonb_typeof(dados_publicaveis) = 'object'),
  hash_anterior bytea not null check (octet_length(hash_anterior) = 32),
  hash bytea not null check (octet_length(hash) = 32),
  primary key (bolao_id, seq)
);

create index evento_auditoria_tipo_idx on public.evento_auditoria (bolao_id, tipo, seq);

-- ---------------------------------------------------------------------------------------------
-- Forma canônica e hash.

create function interno.evento_canonico(p_bolao_id uuid, p_seq bigint, p_tipo text, p_ator uuid,
  p_ocorrido_em timestamptz, p_dados jsonb)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select interno.jcs(pg_catalog.jsonb_build_object(
    'ator_ref', pg_catalog.lower(p_ator::text),
    'bolao_id', pg_catalog.lower(p_bolao_id::text),
    'dados', p_dados,
    'ocorrido_em', pg_catalog.to_char(p_ocorrido_em at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
    'seq', p_seq,
    'tipo', p_tipo,
    'v', 'evento-v1'));
$$;

create function interno.hash_evento(p_anterior bytea, p_canonico text)
returns bytea
language sql
immutable
parallel safe
set search_path = ''
as $$
  select extensions.digest(p_anterior || pg_catalog.convert_to(p_canonico, 'UTF8'), 'sha256');
$$;

-- Verdadeiro se alguma chave (em qualquer nível, inclusive dentro de arrays) é dado pessoal.
create function interno.tem_dado_pessoal(p_valor jsonb)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_tipo text := pg_catalog.jsonb_typeof(p_valor);
begin
  if v_tipo = 'object' then
    return exists (
      select 1 from pg_catalog.jsonb_each(p_valor) e
       where pg_catalog.lower(e.key) = any (array['nome', 'nome_completo', 'telefone', 'cpf', 'chave_pix', 'email'])
          or interno.tem_dado_pessoal(e.value));
  elsif v_tipo = 'array' then
    return exists (select 1 from pg_catalog.jsonb_array_elements(p_valor) a where interno.tem_dado_pessoal(a));
  end if;
  return false;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Único jeito de escrever na cadeia. Trava o bolão primeiro (ordem de locks do 01 §3).

create function public.registrar_evento(p_bolao_id uuid, p_tipo text, p_ator uuid, p_dados jsonb)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_dados jsonb := coalesce(p_dados, '{}'::jsonb);
  v_seq bigint;
  v_anterior bytea;
  v_quando timestamptz := pg_catalog.date_trunc('second', pg_catalog.now());
  v_canonico text;
begin
  perform 1 from public.bolao b where b.id = p_bolao_id for update;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;
  if interno.tem_dado_pessoal(v_dados) then
    perform interno.falhar('dados_pessoais_no_evento');   -- Review Focus 3 (LGPD)
  end if;
  -- grava a forma canônica (1.0 → 1), para o que se lê pela API ser exatamente o que entrou no hash
  v_dados := interno.jcs(v_dados)::jsonb;                  -- jcs_valor_invalido

  select e.seq, e.hash into v_seq, v_anterior
    from public.evento_auditoria e
   where e.bolao_id = p_bolao_id
   order by e.seq desc
   limit 1;
  v_seq := coalesce(v_seq, 0) + 1;
  v_anterior := coalesce(v_anterior, pg_catalog.decode(pg_catalog.repeat('00', 32), 'hex'));

  v_canonico := interno.evento_canonico(p_bolao_id, v_seq, p_tipo, p_ator, v_quando, v_dados);  -- jcs_valor_invalido

  insert into public.evento_auditoria (bolao_id, seq, tipo, ator_ref, ocorrido_em, dados_publicaveis, hash_anterior, hash)
  values (p_bolao_id, v_seq, p_tipo, p_ator, v_quando, v_dados, v_anterior, interno.hash_evento(v_anterior, v_canonico));
  return v_seq;
end;
$$;

-- Primeiro seq em que a cadeia quebra (seq faltando, hash_anterior diferente do hash anterior,
-- ou hash diferente do recalculado); null se íntegra. Usada pela F13.
create function interno.primeira_quebra_cadeia(p_bolao_id uuid)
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
  for r in
    select e.* from public.evento_auditoria e where e.bolao_id = p_bolao_id order by e.seq
  loop
    if r.seq <> v_esperado then
      return v_esperado;
    end if;
    if r.hash_anterior <> v_anterior
       or r.hash <> interno.hash_evento(r.hash_anterior,
            interno.evento_canonico(r.bolao_id, r.seq, r.tipo, r.ator_ref, r.ocorrido_em, r.dados_publicaveis)) then
      return r.seq;
    end if;
    v_anterior := r.hash;
    v_esperado := v_esperado + 1;
  end loop;
  return null;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Append-only: nenhum papel de aplicação altera ou apaga, nem o dono (trigger).

create function interno.auditoria_imutavel()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform interno.falhar('auditoria_imutavel', tg_op);
  return null;
end;
$$;

create trigger evento_auditoria_imutavel
  before update or delete on public.evento_auditoria
  for each row execute function interno.auditoria_imutavel();

create trigger evento_auditoria_sem_truncate
  before truncate on public.evento_auditoria
  for each statement execute function interno.auditoria_imutavel();

alter table public.evento_auditoria enable row level security;

revoke all on public.evento_auditoria from public, anon, authenticated, service_role;
grant select on public.evento_auditoria to authenticated, service_role;

create policy evento_auditoria_membro on public.evento_auditoria
  for select to authenticated
  using (interno.tem_papel(bolao_id, array['organizador', 'coorganizador', 'participante']));

revoke execute on function public.registrar_evento(uuid, text, uuid, jsonb) from public, anon, authenticated;
revoke execute on function interno.evento_canonico(uuid, bigint, text, uuid, timestamptz, jsonb), interno.hash_evento(bytea, text),
  interno.tem_dado_pessoal(jsonb), interno.primeira_quebra_cadeia(uuid), interno.auditoria_imutavel()
  from public, anon, authenticated;
