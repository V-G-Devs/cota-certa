-- F08.1: tabelas de fechamento, cotas elegíveis, lista de jogos e jogos, relógio de servidor
-- interno.agora() e triggers de imutabilidade do selo (D-02, D-13.12, D-14.6).
-- Todas as tabelas têm RLS ligada e nenhum acesso direto do cliente (leitura só pelas RPCs da F08).

-- ---------------------------------------------------------------------------------------------
-- Relógio do servidor. Só obedece cota.agora quando cota.ambiente = 'teste' (testes pgTAP).

create function interno.agora()
returns timestamptz
language plpgsql
stable
set search_path = ''
as $$
declare
  v_amb text;
  v_agora text;
begin
  v_amb := pg_catalog.current_setting('cota.ambiente', true);
  if v_amb = 'teste' then
    v_agora := nullif(pg_catalog.current_setting('cota.agora', true), '');
    if v_agora is not null then
      return v_agora::timestamptz;
    end if;
  end if;
  return pg_catalog.now();
end;
$$;

-- Validação de dezenas de um jogo: 6 a 15 elementos, entre 1 e p_universo, estritamente crescentes.
create function interno.dezenas_validas(p_dezenas smallint[], p_universo smallint default 60)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_len int;
  v_i int;
  v_prev smallint := 0;
  v_d smallint;
begin
  if p_dezenas is null or pg_catalog.array_ndims(p_dezenas) <> 1 then
    return false;
  end if;
  v_len := pg_catalog.array_length(p_dezenas, 1);
  if v_len is null or v_len < 6 or v_len > 15 then
    return false;
  end if;
  for v_i in 1..v_len loop
    v_d := p_dezenas[v_i];
    if v_d is null or v_d < 1 or v_d > p_universo or v_d <= v_prev then
      return false;
    end if;
    v_prev := v_d;
  end loop;
  return true;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Tabelas do fechamento e da lista de jogos.

create table public.fechamento (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null unique references public.bolao(id) on delete restrict,
  corte_em timestamptz not null,
  entrada_canonica text not null,
  entrada_hash bytea not null check (octet_length(entrada_hash) = 32),
  algoritmo_versao text not null,
  total_pago_ct bigint null check (total_pago_ct is null or total_pago_ct >= 0),
  taxas_dedutiveis_ct bigint not null default 0 check (taxas_dedutiveis_ct >= 0),
  orcamento_ct bigint null check (orcamento_ct is null or orcamento_ct >= 0),
  finalizado_em timestamptz null,
  base_final_hash bytea null check (base_final_hash is null or octet_length(base_final_hash) = 32)
);

create table public.cota_elegivel (
  fechamento_id uuid not null references public.fechamento(id) on delete restrict,
  cota_id uuid not null references public.cota(id) on delete restrict,
  titular_id uuid not null references public.participante(id) on delete restrict,
  numero int not null check (numero >= 1),
  peso int not null default 1 check (peso > 0),
  valor_ct bigint not null check (valor_ct > 0),
  primary key (fechamento_id, cota_id),
  unique (fechamento_id, numero)
);

create index cota_elegivel_titular_idx on public.cota_elegivel (fechamento_id, titular_id);

create table public.lista_jogos (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  fechamento_id uuid not null references public.fechamento(id) on delete restrict,
  versao int not null check (versao >= 1),
  base text not null check (base in ('provisoria', 'final')),
  base_hash bytea not null check (octet_length(base_hash) = 32),
  formato text not null check (formato in ('so6', 'equilibrado', 'concentrado')),
  custo_ct bigint not null check (custo_ct >= 0),
  sobra_ct bigint not null check (sobra_ct >= 0),
  resumo jsonb not null default '{}',
  criada_em timestamptz not null default now(),
  selada_em timestamptz null,
  origem_selo text null check (origem_selo in ('manual', 'automatico')),
  lista_canonica text null,
  hash bytea null check (hash is null or octet_length(hash) = 32),
  codigo_publico text null,
  semente_revelada bytea null check (semente_revelada is null or octet_length(semente_revelada) = 32),
  unique (bolao_id, versao)
);

-- Uma única lista selada por bolão.
create unique index lista_jogos_uma_selada_idx on public.lista_jogos (bolao_id)
  where selada_em is not null;
create index lista_jogos_fechamento_idx on public.lista_jogos (fechamento_id, versao desc);

create table public.jogo (
  id uuid primary key default gen_random_uuid(),
  lista_id uuid not null references public.lista_jogos(id) on delete restrict,
  ordem int not null check (ordem >= 1),
  dezenas smallint[] not null check (interno.dezenas_validas(dezenas, 60::smallint)),
  custo_ct bigint not null check (custo_ct > 0),
  origem text not null check (origem in ('ranking', 'surpresinha', 'manual')),
  unique (lista_id, ordem)
);

-- ---------------------------------------------------------------------------------------------
-- Triggers de imutabilidade do selo.

create function interno.bloquear_alteracao_lista_selada()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.selada_em is not null then
    perform interno.falhar('item_selado_imutavel');
  end if;
  if tg_op = 'UPDATE' then
    -- A única atualização permitida em lista_jogos é a que preenche o selo pela primeira vez.
    if new.selada_em is null
       or new.id is distinct from old.id
       or new.bolao_id is distinct from old.bolao_id
       or new.fechamento_id is distinct from old.fechamento_id
       or new.versao is distinct from old.versao
       or new.base is distinct from old.base
       or new.base_hash is distinct from old.base_hash
       or new.formato is distinct from old.formato
       or new.custo_ct is distinct from old.custo_ct
       or new.sobra_ct is distinct from old.sobra_ct
       or new.resumo is distinct from old.resumo
       or new.criada_em is distinct from old.criada_em then
      perform interno.falhar('item_selado_imutavel');
    end if;
    return new;
  end if;
  return old;
end;
$$;

create trigger bloquear_alteracao_lista_selada
  before update or delete on public.lista_jogos
  for each row execute function interno.bloquear_alteracao_lista_selada();

create function interno.bloquear_alteracao_jogo_selado()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_lista_id uuid := case when tg_op = 'DELETE' then old.lista_id else new.lista_id end;
begin
  if exists (
    select 1 from public.lista_jogos l
     where l.id = v_lista_id and l.selada_em is not null
  ) then
    perform interno.falhar('item_selado_imutavel');
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

create trigger bloquear_alteracao_jogo_selado
  before insert or update or delete on public.jogo
  for each row execute function interno.bloquear_alteracao_jogo_selado();

-- ---------------------------------------------------------------------------------------------
-- RLS ligada e acesso direto fechado para anon/authenticated.

alter table public.fechamento enable row level security;
alter table public.cota_elegivel enable row level security;
alter table public.lista_jogos enable row level security;
alter table public.jogo enable row level security;

revoke all on public.fechamento, public.cota_elegivel, public.lista_jogos, public.jogo
  from public, anon, authenticated;

revoke execute on function
  interno.agora(),
  interno.dezenas_validas(smallint[], smallint),
  interno.bloquear_alteracao_lista_selada(),
  interno.bloquear_alteracao_jogo_selado()
  from public, anon, authenticated;
grant execute on function
  interno.agora(),
  interno.dezenas_validas(smallint[], smallint)
  to service_role;
