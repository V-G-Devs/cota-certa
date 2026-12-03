create table public.rateio (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id),
  resultado_id uuid not null references public.resultado(id),
  fechamento_id uuid not null references public.fechamento(id),
  versao int not null check (versao > 0),
  estado text not null check (estado in ('estimado', 'calculado', 'confirmado', 'substituido')),
  metodo text not null check (metodo in ('estimativa', 'liquido_informado')),
  bruto_ct bigint check (bruto_ct >= 0),
  ir_ct bigint check (ir_ct >= 0),
  liquido_est_ct bigint check (liquido_est_ct >= 0),
  recebido_ct bigint check (recebido_ct >= 0),
  diferenca_ct bigint,
  justificativa text,
  comprovante_id uuid references public.arquivo(id),
  estimativa_incompleta boolean not null default false,
  criado_em timestamptz not null default pg_catalog.now(),
  confirmado_em timestamptz,
  unique (bolao_id, versao)
);

create unique index rateio_confirmado_idx on public.rateio (bolao_id) where estado = 'confirmado';

create table public.premio_cota (
  rateio_id uuid not null references public.rateio(id),
  cota_id uuid not null references public.cota(id),
  cota_numero int not null check (cota_numero > 0),
  titular_id uuid not null references public.participante(id),
  valor_ct bigint not null check (valor_ct >= 0),
  ordem_resto int not null check (ordem_resto > 0),
  primary key (rateio_id, cota_id)
);

create table public.premio_participante (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  rateio_id uuid not null references public.rateio(id),
  participante_id uuid not null references public.participante(id),
  valor_ct bigint not null check (valor_ct >= 0),
  estado text not null check (estado in ('a_pagar', 'enviado', 'recebido', 'contestado')),
  enviado_em timestamptz,
  recebido_em timestamptz,
  pix_versao int,
  comprovante_id uuid references public.arquivo(id),
  declarado_por uuid references public.perfil(id),
  nao_confirmado_pelo_participante boolean not null default false,
  contestacao_motivo text,
  unique (rateio_id, participante_id)
);

create index premio_participante_pendente_idx on public.premio_participante (estado)
  where estado in ('a_pagar', 'enviado', 'contestado');

alter table public.rateio enable row level security;
alter table public.premio_cota enable row level security;
alter table public.premio_participante enable row level security;
revoke all on public.rateio, public.premio_cota, public.premio_participante
  from public, anon, authenticated, service_role, cota_equipe;

create function interno.ratear_maior_resto_sql(p_total_ct bigint, p_cotas jsonb)
returns table (cota_id uuid, valor_ct bigint, ordem_resto int)
language plpgsql
immutable
set search_path = ''
as $$
begin
  if p_total_ct is null or p_total_ct < 0 then
    perform interno.falhar('total_invalido');
  end if;
  if p_cotas is null or p_cotas = '[]'::jsonb then
    perform interno.falhar('sem_cotas_elegiveis');
  end if;
  if pg_catalog.jsonb_typeof(p_cotas) <> 'array' or exists (
    select 1 from pg_catalog.jsonb_to_recordset(p_cotas) c(cota_id uuid, numero int, peso int)
    where c.cota_id is null or c.numero is null or c.numero < 1 or c.peso is null or c.peso < 1
  ) then
    perform interno.falhar('cotas_invalidas');
  end if;

  -- numeric guarda o produto inteiro mesmo quando excede bigint.
  return query
    with produtos as (
      select c.cota_id, c.numero, p_total_ct::numeric * c.peso as produto,
             pg_catalog.sum(c.peso) over ()::numeric as divisor
      from pg_catalog.jsonb_to_recordset(p_cotas) c(cota_id uuid, numero int, peso int)
    ), parcelas as (
      select p.cota_id, p.numero, pg_catalog.div(p.produto, p.divisor) as base,
             pg_catalog.mod(p.produto, p.divisor) as resto
      from produtos p
    ), ordem as (
      select p.cota_id, p.numero, p.base, pg_catalog.sum(p.base) over () as soma,
             pg_catalog.row_number() over (order by p.resto desc, p.numero) as posicao
      from parcelas p
    )
    select o.cota_id, (o.base + (o.posicao <= p_total_ct - o.soma)::int)::bigint, o.posicao::int
    from ordem o order by o.numero;
end;
$$;

revoke execute on function interno.ratear_maior_resto_sql(bigint, jsonb)
  from public, anon, authenticated;

