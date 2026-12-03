-- F07.1: tabela public.sugestao com RLS do próprio participante (L-33, D-14.1).
-- Escrita só pela RPC salvar_sugestao (F07.2); leitura direta só da própria linha.
-- Organizador e co-organizador nunca leem sugestões de outros. Fora da publicação supabase_realtime.

create table public.sugestao (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  participante_id uuid not null references public.participante(id) on delete restrict,
  titular_perfil_id uuid null references public.perfil(id) on delete restrict,
  dezenas smallint[] null,
  surpresinha boolean not null default false,
  atualizada_em timestamptz not null default now(),
  unique (bolao_id, participante_id),
  constraint sugestao_modo_dezenas_check check (
    (surpresinha and dezenas is null)
    or (not surpresinha and array_ndims(dezenas) = 1 and array_length(dezenas, 1) between 1 and 6)
  )
);

create index sugestao_participante_idx on public.sugestao (participante_id);
create index sugestao_titular_perfil_idx on public.sugestao (titular_perfil_id) where titular_perfil_id is not null;

create function interno.preencher_titular_sugestao()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  select pa.perfil_id into new.titular_perfil_id
    from public.participante pa
   where pa.id = new.participante_id;
  return new;
end;
$$;

create trigger sugestao_titular_perfil
  before insert or update of participante_id on public.sugestao
  for each row execute function interno.preencher_titular_sugestao();

alter table public.sugestao enable row level security;

revoke all on public.sugestao from public, anon, authenticated;
grant select on public.sugestao to authenticated;

create policy sugestao_proprio_participante on public.sugestao
  for select to authenticated
  using (titular_perfil_id = (select p.id from public.perfil p where p.auth_id = (select auth.uid())));

revoke execute on function interno.preencher_titular_sugestao() from public, anon, authenticated;
