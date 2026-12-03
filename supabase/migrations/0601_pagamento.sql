-- F06.1: tabelas de pagamento, pagamento_cota, ajuste_cota e ciencia_chave_pix com RLS fechada.
-- Dinheiro sempre em centavos inteiros (bigint). Nenhuma entra na publicação supabase_realtime.
-- Escrita só por RPC security definer; leitura direta só do próprio titular em pagamento e ajuste_cota.

-- ---------------------------------------------------------------------------------------------
-- Pagamento e alocação por cota.

create table public.pagamento (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  reserva_id uuid not null references public.reserva(id) on delete restrict,
  recebedor_versao_id uuid null references public.chave_pix_historico(id) on delete restrict,
  titular_perfil_id uuid null references public.perfil(id) on delete restrict,
  meio text not null check (meio in ('pix_chave', 'pix_abacatepay', 'dinheiro', 'autodeclarado')),
  estado text not null default 'criado' check (estado in (
    'criado', 'aguardando', 'informado', 'verificando', 'confirmado', 'divergente',
    'expirado', 'cancelado', 'verificacao_pendente', 'nao_localizado', 'devolvido_parcial', 'devolvido'
  )),
  valor_esperado_ct bigint not null check (valor_esperado_ct > 0),
  valor_recebido_ct bigint null check (valor_recebido_ct >= 0),
  taxa_ct bigint null check (taxa_ct >= 0),
  txid text null,
  conta_ref text null,
  cobranca_ref text null,
  expira_em timestamptz null,
  informado_em timestamptz null,
  pago_em timestamptz null,
  confirmado_por uuid null references public.perfil(id) on delete restrict,
  confirmado_em timestamptz null,
  comprovante_id uuid null,              -- FK para arquivo acrescentada na F10
  nota text null,
  chave_repeticao text null,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now()
);

create unique index pagamento_bolao_txid_idx on public.pagamento (bolao_id, txid) where txid is not null;
create unique index pagamento_reserva_chave_repeticao_idx on public.pagamento (reserva_id, chave_repeticao)
  where chave_repeticao is not null;
create unique index pagamento_conta_cobranca_idx on public.pagamento (conta_ref, cobranca_ref)
  where conta_ref is not null and cobranca_ref is not null;
create index pagamento_reserva_estado_idx on public.pagamento (reserva_id, estado);
create index pagamento_bolao_estado_idx on public.pagamento (bolao_id, estado);

create trigger pagamento_atualizado_em
  before update on public.pagamento
  for each row execute function interno.tocar_atualizado_em();

create function interno.preencher_titular_pagamento()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  select pa.perfil_id into new.titular_perfil_id
    from public.reserva r
    join public.participante pa on pa.id = r.participante_id
   where r.id = new.reserva_id;
  return new;
end;
$$;

create trigger pagamento_titular_perfil
  before insert or update of reserva_id on public.pagamento
  for each row execute function interno.preencher_titular_pagamento();

create table public.pagamento_cota (
  pagamento_id uuid not null references public.pagamento(id) on delete restrict,
  cota_id uuid not null references public.cota(id) on delete restrict,
  valor_alocado_ct bigint not null check (valor_alocado_ct > 0),
  ativo boolean not null default false,
  primary key (pagamento_id, cota_id)
);

-- No máximo uma alocação confirmada ativa por cota.
create unique index pagamento_cota_ativa_idx on public.pagamento_cota (cota_id) where ativo;

-- ---------------------------------------------------------------------------------------------
-- Ajustes de cota (desistência, devolução, excesso, transferência, verificação, cancelamento...).

create table public.ajuste_cota (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  reserva_id uuid null references public.reserva(id) on delete restrict,
  cota_id uuid null references public.cota(id) on delete restrict,
  pagamento_id uuid null references public.pagamento(id) on delete restrict,
  tipo text not null check (tipo in (
    'desistencia', 'fora_do_jogo', 'verificacao', 'excesso',
    'duplicidade', 'transferencia', 'cancelamento', 'nao_registrado'
  )),
  valor_ct bigint not null check (valor_ct >= 0),
  valor_devolvido_ct bigint not null default 0 check (valor_devolvido_ct >= 0),
  estado text not null check (estado in (
    'pendente', 'parcial', 'devolvido', 'registrado', 'nao_localizado', 'cancelado'
  )),
  titular_origem_id uuid null references public.participante(id) on delete restrict,
  titular_destino_id uuid null references public.participante(id) on delete restrict,
  titular_origem_perfil_id uuid null references public.perfil(id) on delete restrict,
  titular_destino_perfil_id uuid null references public.perfil(id) on delete restrict,
  comprovante_id uuid null,              -- FK para arquivo acrescentada na F10
  motivo text null,
  chave_fato text not null,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now(),
  unique (bolao_id, chave_fato),
  constraint ajuste_cota_devolvido_check check (valor_devolvido_ct <= valor_ct)
);

create index ajuste_cota_bolao_estado_idx on public.ajuste_cota (bolao_id, estado);
create index ajuste_cota_reserva_idx on public.ajuste_cota (reserva_id) where reserva_id is not null;

create trigger ajuste_cota_atualizado_em
  before update on public.ajuste_cota
  for each row execute function interno.tocar_atualizado_em();

create function interno.preencher_titular_ajuste()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_origem_part uuid := new.titular_origem_id;
begin
  if v_origem_part is null and new.reserva_id is not null then
    select r.participante_id into v_origem_part from public.reserva r where r.id = new.reserva_id;
  end if;
  if v_origem_part is not null then
    select pa.perfil_id into new.titular_origem_perfil_id from public.participante pa where pa.id = v_origem_part;
  else
    new.titular_origem_perfil_id := null;
  end if;
  if new.titular_destino_id is not null then
    select pa.perfil_id into new.titular_destino_perfil_id from public.participante pa where pa.id = new.titular_destino_id;
  else
    new.titular_destino_perfil_id := null;
  end if;
  return new;
end;
$$;

create trigger ajuste_cota_titular_perfil
  before insert or update of reserva_id, titular_origem_id, titular_destino_id on public.ajuste_cota
  for each row execute function interno.preencher_titular_ajuste();

-- ---------------------------------------------------------------------------------------------
-- Ciência de troca da chave Pix (alerta D06).

create table public.ciencia_chave_pix (
  participante_id uuid not null references public.participante(id) on delete restrict,
  chave_versao_id uuid not null references public.chave_pix_historico(id) on delete restrict,
  confirmada_em timestamptz not null default now(),
  primary key (participante_id, chave_versao_id)
);

-- ---------------------------------------------------------------------------------------------
-- RLS e privilégios.

alter table public.pagamento enable row level security;
alter table public.pagamento_cota enable row level security;
alter table public.ajuste_cota enable row level security;
alter table public.ciencia_chave_pix enable row level security;

revoke all on public.pagamento, public.pagamento_cota, public.ajuste_cota, public.ciencia_chave_pix
  from public, anon, authenticated;

grant select on public.pagamento, public.ajuste_cota to authenticated;

create policy pagamento_titular on public.pagamento
  for select to authenticated
  using (titular_perfil_id = (select p.id from public.perfil p where p.auth_id = (select auth.uid())));

create policy ajuste_cota_titular on public.ajuste_cota
  for select to authenticated
  using ((select p.id from public.perfil p where p.auth_id = (select auth.uid()))
         in (titular_origem_perfil_id, titular_destino_perfil_id));

revoke execute on function interno.preencher_titular_pagamento(), interno.preencher_titular_ajuste()
  from public, anon, authenticated;
