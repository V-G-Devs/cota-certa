-- F10.1: tabelas de evidência (arquivo, carimbo_tempo, bilhete, bilhete_jogo),
-- FK registro_jogo.prova_arquivo_id -> arquivo.id, triggers de imutabilidade e RLS.

create table public.arquivo (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  categoria text not null check (categoria in ('bilhete_original', 'bilhete_publico', 'prova_registro', 'comprovante')),
  bucket text not null,
  storage_key text not null unique,
  mime text not null,
  bytes bigint not null check (bytes > 0),
  hash bytea not null check (octet_length(hash) = 32),
  criado_em timestamptz not null default now(),
  enviado_por uuid not null references public.perfil(id) on delete restrict
);

create index arquivo_bolao_categoria_idx on public.arquivo (bolao_id, categoria);

create table public.carimbo_tempo (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null,
  seq bigint not null,
  hash_ancorado bytea not null check (octet_length(hash_ancorado) = 32),
  estado text not null default 'pendente' check (estado in ('pendente', 'carimbado', 'erro')),
  emissor text null,
  token bytea null,
  carimbado_em timestamptz null,
  tentativas int not null default 0 check (tentativas >= 0),
  proxima_tentativa_em timestamptz not null default now(),
  ultimo_erro text null,
  unique (bolao_id, seq),
  foreign key (bolao_id, seq) references public.evento_auditoria(bolao_id, seq) on delete restrict
);

create index carimbo_tempo_pendentes_idx on public.carimbo_tempo (estado, proxima_tentativa_em)
  where estado in ('pendente', 'erro');

create table public.bilhete (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  arquivo_original_id uuid not null references public.arquivo(id) on delete restrict,
  arquivo_redigido_id uuid not null references public.arquivo(id) on delete restrict,
  hash_original bytea not null check (octet_length(hash_original) = 32),
  recebido_em timestamptz not null,
  classificacao text not null check (classificacao in ('no_prazo', 'apos_limite', 'apos_sorteio')),
  origem_captura text null check (origem_captura is null or origem_captura in ('camera', 'galeria')),
  enviado_por uuid not null references public.perfil(id) on delete restrict,
  substitui_id uuid null references public.bilhete(id) on delete restrict,
  evento_seq bigint not null,
  carimbo_id uuid null references public.carimbo_tempo(id) on delete restrict,
  unique (bolao_id, hash_original)
);

create index bilhete_bolao_seq_idx on public.bilhete (bolao_id, evento_seq);

create table public.bilhete_jogo (
  bilhete_id uuid not null references public.bilhete(id) on delete restrict,
  jogo_id uuid not null references public.jogo(id) on delete restrict,
  registro_versao int null,
  primary key (bilhete_id, jogo_id)
);

create index bilhete_jogo_jogo_idx on public.bilhete_jogo (jogo_id);

-- FK prometida pela F09.1 em public.registro_jogo.
alter table public.registro_jogo
  add constraint registro_jogo_prova_arquivo_fkey
  foreign key (prova_arquivo_id) references public.arquivo(id) on delete restrict;

-- ---------------------------------------------------------------------------------------------
-- Triggers de imutabilidade (item_selado_imutavel).

create function interno.bloquear_alteracao_evidencia()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform interno.falhar('item_selado_imutavel');
  return null;
end;
$$;

create trigger bloquear_alteracao_arquivo
  before update or delete on public.arquivo
  for each row execute function interno.bloquear_alteracao_evidencia();

create trigger bloquear_truncate_arquivo
  before truncate on public.arquivo
  for each statement execute function interno.bloquear_alteracao_evidencia();

create trigger bloquear_alteracao_bilhete_jogo
  before update or delete on public.bilhete_jogo
  for each row execute function interno.bloquear_alteracao_evidencia();

create trigger bloquear_truncate_bilhete_jogo
  before truncate on public.bilhete_jogo
  for each statement execute function interno.bloquear_alteracao_evidencia();

create function interno.bloquear_alteracao_bilhete()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' then
    -- Em bilhete, apenas vincular carimbo_id de nulo para preenchido é permitido.
    if old.carimbo_id is null
       and new.carimbo_id is not null
       and new.id is not distinct from old.id
       and new.bolao_id is not distinct from old.bolao_id
       and new.arquivo_original_id is not distinct from old.arquivo_original_id
       and new.arquivo_redigido_id is not distinct from old.arquivo_redigido_id
       and new.hash_original is not distinct from old.hash_original
       and new.recebido_em is not distinct from old.recebido_em
       and new.classificacao is not distinct from old.classificacao
       and new.origem_captura is not distinct from old.origem_captura
       and new.enviado_por is not distinct from old.enviado_por
       and new.substitui_id is not distinct from old.substitui_id
       and new.evento_seq is not distinct from old.evento_seq then
      return new;
    end if;
  end if;
  perform interno.falhar('item_selado_imutavel');
  return null;
end;
$$;

create trigger bloquear_alteracao_bilhete
  before update or delete on public.bilhete
  for each row execute function interno.bloquear_alteracao_bilhete();

create trigger bloquear_truncate_bilhete
  before truncate on public.bilhete
  for each statement execute function interno.bloquear_alteracao_evidencia();

revoke execute on function
  interno.bloquear_alteracao_evidencia(),
  interno.bloquear_alteracao_bilhete()
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- RLS ligada: leitura para membros do bolão (com restrição de original/comprovante em arquivo);
-- nenhuma escrita direta pelo cliente.

alter table public.arquivo enable row level security;
alter table public.carimbo_tempo enable row level security;
alter table public.bilhete enable row level security;
alter table public.bilhete_jogo enable row level security;

revoke all on public.arquivo, public.carimbo_tempo, public.bilhete, public.bilhete_jogo
  from public, anon, authenticated;

grant select on public.arquivo, public.carimbo_tempo, public.bilhete, public.bilhete_jogo
  to authenticated;

create policy arquivo_membro on public.arquivo
  for select to authenticated
  using (
    case
      when categoria = 'bilhete_original' then
        interno.tem_papel(bolao_id, array['organizador', 'coorganizador'])
      when categoria = 'comprovante' then
        interno.tem_papel(bolao_id, array['organizador'])
        or enviado_por = (select p.id from public.perfil p where p.auth_id = (select auth.uid()))
      else
        interno.tem_papel(bolao_id, array['organizador', 'coorganizador', 'participante'])
    end
  );

create policy carimbo_tempo_membro on public.carimbo_tempo
  for select to authenticated
  using (interno.tem_papel(bolao_id, array['organizador', 'coorganizador', 'participante']));

create policy bilhete_membro on public.bilhete
  for select to authenticated
  using (interno.tem_papel(bolao_id, array['organizador', 'coorganizador', 'participante']));

create policy bilhete_jogo_membro on public.bilhete_jogo
  for select to authenticated
  using (
    exists (
      select 1 from public.bilhete b
       where b.id = bilhete_id
         and interno.tem_papel(b.bolao_id, array['organizador', 'coorganizador', 'participante'])
    )
  );
