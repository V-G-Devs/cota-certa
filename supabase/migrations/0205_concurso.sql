-- F02.5: concurso da loteria. Leitura pública; sem escrita pelo cliente.

create table public.concurso (
  id uuid primary key default gen_random_uuid(),
  config_id uuid not null references public.config_loteria(id) on delete restrict,
  modalidade text not null,
  numero int not null,
  nome text not null,
  fuso text not null,
  encerra_apostas_em timestamptz not null,
  sorteio_previsto_em timestamptz not null,
  sorteio_real_em timestamptz null,
  status text not null default 'aberto' check (status in ('aberto', 'apostas_encerradas', 'sorteado')),
  origem_calendario text not null,
  unique (modalidade, numero)
);

create index concurso_sorteio_previsto_em_idx on public.concurso (sorteio_previsto_em);

alter table public.concurso enable row level security;

revoke all on public.concurso from anon, authenticated;
grant select on public.concurso to anon, authenticated;

create policy concurso_leitura on public.concurso
  for select to anon, authenticated
  using (true);
