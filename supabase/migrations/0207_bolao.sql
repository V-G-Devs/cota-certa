-- F02.6: bolão e papéis no bolão, com RLS por associação.
-- Os `check` de canal_registro, modo_pix, modo_numeros e formato ficam com a F04.

create table public.bolao (
  id uuid primary key default gen_random_uuid(),
  grupo_id uuid null,                    -- FK acrescentada pela F04
  organizador_id uuid not null references public.perfil(id) on delete restrict,
  concurso_id uuid not null references public.concurso(id) on delete restrict,
  nome text not null check (char_length(nome) between 3 and 40),
  cor text null,
  estado text not null default 'rascunho' check (estado in
    ('rascunho', 'aberto', 'fechado', 'montado', 'registrado', 'sorteado', 'rateado', 'encerrado', 'cancelado')),
  tipo text not null default 'amigos' check (tipo in ('amigos', 'caixa')),
  canal_registro text null,
  modo_pix text null,
  modo_numeros text null,
  formato text null,
  cota_ct bigint null check (cota_ct > 0),
  total_cotas int null check (total_cotas > 0),
  max_por_pessoa int null,
  fecha_em timestamptz null,
  fechado_em timestamptz null,
  conciliacao_ate timestamptz null,
  selo_limite_em timestamptz null,
  registro_nao_declarado_em timestamptz null,
  plano_id uuid null,                    -- FK pela F16
  exige_aprovacao boolean not null default false,
  config_versao_id uuid null references public.config_loteria(id) on delete restrict,
  compromisso_semente bytea null check (octet_length(compromisso_semente) = 32),
  semente_cifrada bytea null,            -- nunca legível pelo cliente (Review Focus 4)
  cancelado_motivo text null,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now(),
  constraint bolao_max_por_pessoa_check check (max_por_pessoa between 1 and total_cotas),
  constraint bolao_config_congelada_check check (estado = 'rascunho' or config_versao_id is not null)
);

create index bolao_organizador_idx on public.bolao (organizador_id);
create index bolao_concurso_estado_idx on public.bolao (concurso_id, estado);
create index bolao_estado_fecha_em_idx on public.bolao (estado, fecha_em);

create trigger bolao_atualizado_em
  before update on public.bolao
  for each row execute function interno.tocar_atualizado_em();

create table public.bolao_papel (
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  perfil_id uuid not null references public.perfil(id) on delete restrict,
  papel text not null check (papel in ('organizador', 'coorganizador', 'participante')),
  ativo boolean not null default true,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now(),
  primary key (bolao_id, perfil_id, papel)
);

-- no máximo um co-organizador ativo (D-13.7) e um organizador ativo
create unique index bolao_papel_um_coorganizador_idx on public.bolao_papel (bolao_id)
  where papel = 'coorganizador' and ativo;
create unique index bolao_papel_um_organizador_idx on public.bolao_papel (bolao_id)
  where papel = 'organizador' and ativo;
create index bolao_papel_perfil_idx on public.bolao_papel (perfil_id, papel);

create trigger bolao_papel_atualizado_em
  before update on public.bolao_papel
  for each row execute function interno.tocar_atualizado_em();

-- ---------------------------------------------------------------------------------------------
-- RLS e privilégios. Escrita só por RPC (F04+). bolao e bolao_papel ficam fora do Realtime.

alter table public.bolao enable row level security;
alter table public.bolao_papel enable row level security;

revoke all on public.bolao from anon, authenticated;
revoke all on public.bolao_papel from anon, authenticated;

-- privilégio de coluna: todas menos semente_cifrada (Review Focus 4)
grant select (id, grupo_id, organizador_id, concurso_id, nome, cor, estado, tipo, canal_registro, modo_pix,
  modo_numeros, formato, cota_ct, total_cotas, max_por_pessoa, fecha_em, fechado_em, conciliacao_ate,
  selo_limite_em, registro_nao_declarado_em, plano_id, exige_aprovacao, config_versao_id,
  compromisso_semente, cancelado_motivo, criado_em, atualizado_em)
  on public.bolao to authenticated;
grant select on public.bolao_papel to authenticated;

-- Provisória: a F02.7 troca por interno.tem_papel.
create policy bolao_membro on public.bolao
  for select to authenticated
  using (exists (
    select 1 from public.bolao_papel bp
     where bp.bolao_id = bolao.id and bp.ativo
       and bp.papel in ('organizador', 'coorganizador', 'participante')
       and bp.perfil_id = (select p.id from public.perfil p where p.auth_id = auth.uid())));

-- Só as próprias linhas. A política "organizador vê todas" entra na F02.7 via interno.tem_papel,
-- porque uma política de bolao_papel que consulta bolao_papel entraria em recursão de RLS.
create policy bolao_papel_proprio on public.bolao_papel
  for select to authenticated
  using (perfil_id = (select p.id from public.perfil p where p.auth_id = auth.uid()));
