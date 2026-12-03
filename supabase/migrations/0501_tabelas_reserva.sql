-- F05.1: participação no bolão (participante, fila, reserva, cota, aceite dos combinados, token de
-- verificação), cotas livres na publicação, contagens reais e limite de tentativas por chave (L-24).
-- Todas com RLS e sem nenhum acesso direto do cliente: leitura e escrita só pelas RPCs. Nenhuma entra
-- na publicação supabase_realtime (01 §7).

-- ---------------------------------------------------------------------------------------------
-- Participante (nome curto é o que os outros veem; o resto fica em participante_privado).

create table public.participante (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  perfil_id uuid null references public.perfil(id) on delete restrict,   -- nulo no cadastro manual
  nome_curto text not null check (char_length(nome_curto) between 1 and 40),
  status text not null default 'ativo'
    check (status in ('pendente_aprovacao', 'na_fila', 'ativo', 'recusado', 'saiu')),
  origem text not null check (origem in ('app', 'presencial')),
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now()
);

create unique index participante_bolao_perfil_idx on public.participante (bolao_id, perfil_id) where perfil_id is not null;
create index participante_bolao_status_idx on public.participante (bolao_id, status);
create index participante_perfil_idx on public.participante (perfil_id) where perfil_id is not null;

create trigger participante_atualizado_em
  before update on public.participante
  for each row execute function interno.tocar_atualizado_em();

create table public.participante_privado (
  participante_id uuid primary key references public.participante(id) on delete restrict,
  nome_completo text not null check (char_length(nome_completo) between 1 and 80),
  contato_cifrado bytea null,
  pix_premio_cifrado bytea null,
  cpf_cifrado bytea null,
  versao_pix int not null default 0 check (versao_pix >= 0)
);

-- ---------------------------------------------------------------------------------------------
-- Lista de espera e pedidos de aprovação. Uma entrada ativa por participante e bolão.

create table public.fila_entrada (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  participante_id uuid not null references public.participante(id) on delete restrict,
  motivo text not null check (motivo in ('lotacao', 'aprovacao')),
  quantidade int not null check (quantidade >= 1),
  estado text not null default 'aguardando'
    check (estado in ('aguardando', 'ofertada', 'aprovada', 'recusada', 'atendida', 'expirada', 'cancelada')),
  entrou_em timestamptz not null default now(),
  oferta_ate timestamptz null,
  ofertas int not null default 0 check (ofertas >= 0),   -- número da oferta (referência do aviso)
  decidido_em timestamptz null,
  motivo_decisao text null check (char_length(motivo_decisao) <= 200),
  constraint fila_entrada_oferta_check check (estado <> 'ofertada' or oferta_ate is not null)
);

create unique index fila_entrada_ativa_idx on public.fila_entrada (bolao_id, participante_id)
  where estado in ('aguardando', 'ofertada');
create index fila_entrada_ordem_idx on public.fila_entrada (bolao_id, estado, entrou_em);

-- ---------------------------------------------------------------------------------------------
-- Reserva e cota.

create table public.reserva (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  participante_id uuid not null references public.participante(id) on delete restrict,
  estado text not null default 'ativa' check (estado in ('ativa', 'expirada', 'desistente', 'convertida')),
  criada_em timestamptz not null default now(),
  expira_em timestamptz not null,
  versao_recebedor_id uuid null references public.chave_pix_historico(id) on delete restrict,
  total_ct bigint not null check (total_ct >= 0)
);

create index reserva_ativa_vencimento_idx on public.reserva (bolao_id, expira_em) where estado = 'ativa';
create index reserva_participante_idx on public.reserva (participante_id, criada_em desc);

create table public.cota (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  numero int not null check (numero >= 1),
  reserva_id uuid null references public.reserva(id) on delete restrict,
  titular_id uuid null references public.participante(id) on delete restrict,
  estado text not null default 'livre' check (estado in ('livre', 'reservada', 'aguardando_pagamento', 'paga')),
  valor_ct bigint not null check (valor_ct > 0),
  nota_compartilhamento text null check (char_length(nota_compartilhamento) <= 60),
  unique (bolao_id, numero),
  constraint cota_livre_sem_titular_check check ((estado = 'livre') = (titular_id is null))
);

create index cota_bolao_estado_idx on public.cota (bolao_id, estado, numero);
create index cota_titular_idx on public.cota (titular_id) where titular_id is not null;
create index cota_reserva_idx on public.cota (reserva_id) where reserva_id is not null;

-- ---------------------------------------------------------------------------------------------
-- Aceite dos combinados (hash = combinado_versao.hash da versão aceita, SHA-256 do JCS).

create table public.aceite_combinado (
  participante_id uuid not null references public.participante(id) on delete restrict,
  versao_id uuid not null references public.combinado_versao(id) on delete restrict,
  hash bytea not null check (octet_length(hash) = 32),
  aceito_em timestamptz not null default now(),
  declarou_18 boolean not null,
  origem text not null check (origem in ('app', 'presencial')),
  prova_ref text null,
  primary key (participante_id, versao_id)
);

-- ---------------------------------------------------------------------------------------------
-- Token de verificação por atribuição de cota (só o hash; o token é recalculado por HMAC).

create table public.verificacao_cota (
  id uuid primary key default gen_random_uuid(),
  cota_id uuid not null references public.cota(id) on delete restrict,
  reserva_id uuid not null references public.reserva(id) on delete restrict,
  token_hash bytea not null unique check (octet_length(token_hash) = 32),
  emitido_em timestamptz not null default now(),
  revogado_em timestamptz null
);

create unique index verificacao_cota_ativa_idx on public.verificacao_cota (cota_id) where revogado_em is null;

-- ---------------------------------------------------------------------------------------------
-- RLS ligada, nenhuma política, nenhum privilégio para o cliente.

alter table public.participante enable row level security;
alter table public.participante_privado enable row level security;
alter table public.fila_entrada enable row level security;
alter table public.reserva enable row level security;
alter table public.cota enable row level security;
alter table public.aceite_combinado enable row level security;
alter table public.verificacao_cota enable row level security;

revoke all on public.participante, public.participante_privado, public.fila_entrada, public.reserva, public.cota,
  public.aceite_combinado, public.verificacao_cota from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- Limite de tentativas por chave e janela fixa (L-24). Chave sem dado pessoal (ex.: hash do IP).

create table interno.limite_tentativa (
  chave text not null check (char_length(chave) between 1 and 200),
  janela_inicio timestamptz not null,
  contagem int not null default 0,
  primary key (chave, janela_inicio)
);

revoke all on interno.limite_tentativa from public, anon, authenticated;

-- Conta uma tentativa na janela atual; false quando passou de p_maximo.
create function interno.consumir_limite(p_chave text, p_maximo int, p_janela interval)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_inicio timestamptz := pg_catalog.date_bin(p_janela, pg_catalog.now(), timestamptz '2000-01-01 00:00+00');
  v_contagem int;
begin
  insert into interno.limite_tentativa as l (chave, janela_inicio, contagem)
  values (p_chave, v_inicio, 1)
  on conflict (chave, janela_inicio) do update set contagem = l.contagem + 1
  returning l.contagem into v_contagem;
  return v_contagem <= p_maximo;
end;
$$;

create function interno.limpar_limites()
returns int
language sql
security definer
set search_path = ''
as $$
  with apagadas as (
    delete from interno.limite_tentativa l where l.janela_inicio < pg_catalog.now() - interval '1 day' returning 1)
  select count(*)::int from apagadas;
$$;

-- ---------------------------------------------------------------------------------------------
-- Pontos de extensão da F04.

-- Cotas livres numeradas de 1 a N na mesma transação de publicar_bolao.
create or replace function interno.apos_publicar(p_bolao_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.cota (bolao_id, numero, estado, valor_ct)
  select b.id, g, 'livre', b.cota_ct
    from public.bolao b, pg_catalog.generate_series(1, b.total_cotas) g
   where b.id = p_bolao_id
  on conflict (bolao_id, numero) do nothing;
end;
$$;

-- Rascunho (ainda sem cotas): todas livres, como na F04. reservadas inclui aguardando_pagamento.
-- pagas e total_pago_ct ficam completos com a F06.
create or replace function interno.contagens_cotas(p_bolao_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case when b.estado = 'rascunho' or not exists (select 1 from public.cota c where c.bolao_id = b.id) then
           pg_catalog.jsonb_build_object('livres', coalesce(b.total_cotas, 0), 'reservadas', 0, 'pagas', 0,
             'total_pago_ct', 0, 'em_oferta', 0)
         else (
           select pg_catalog.jsonb_build_object(
             'livres', count(*) filter (where c.estado = 'livre'),
             'reservadas', count(*) filter (where c.estado in ('reservada', 'aguardando_pagamento')),
             'pagas', count(*) filter (where c.estado = 'paga'),
             'total_pago_ct', coalesce(sum(c.valor_ct) filter (where c.estado = 'paga'), 0),
             'em_oferta', (select coalesce(sum(f.quantidade), 0) from public.fila_entrada f
                            where f.bolao_id = b.id and f.estado = 'ofertada'))
             from public.cota c where c.bolao_id = b.id)
         end
    from public.bolao b where b.id = p_bolao_id;
$$;

-- Cotas que uma reserva nova pode levar: livres menos as seguradas por oferta da fila.
create function interno.cotas_disponiveis(p_bolao_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select greatest(0,
    (select count(*)::int from public.cota c where c.bolao_id = p_bolao_id and c.estado = 'livre')
    - (select coalesce(sum(f.quantidade), 0)::int from public.fila_entrada f
        where f.bolao_id = p_bolao_id and f.estado = 'ofertada'));
$$;

-- Exclusão de conta (F03.7): acrescenta a anonimização do cadastro de participante e mantém os
-- passos anteriores. Cotas, reservas e aceites ficam (histórico); o nome some.
create or replace function interno.desvincular_titular(p_perfil_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_auth uuid;
  v_bolao record;
begin
  select p.auth_id into v_auth from public.perfil p where p.id = p_perfil_id for update;
  if not found then
    perform interno.falhar('perfil_inexistente');
  end if;

  update public.bolao_papel bp set ativo = false
   where bp.perfil_id = p_perfil_id and bp.papel = 'coorganizador' and bp.ativo;

  for v_bolao in
    select b.id from public.bolao b
     where b.organizador_id = p_perfil_id and b.estado = 'rascunho'
     order by b.id
  loop
    perform public.travar_bolao(v_bolao.id);
    update public.bolao b
       set estado = 'cancelado', cancelado_motivo = 'conta_excluida',
           config_versao_id = coalesce(b.config_versao_id, (public.config_vigente(b.id)).id)
     where b.id = v_bolao.id;
    perform public.registrar_evento(v_bolao.id, 'bolao_cancelado', null, '{"motivo": "conta_excluida"}'::jsonb);
  end loop;

  -- F05: participação vira "Participante removido"; contato e chaves cifradas apagados
  update public.participante pa set nome_curto = 'Participante removido' where pa.perfil_id = p_perfil_id;
  update public.participante_privado pp
     set nome_completo = 'Participante removido', contato_cifrado = null, pix_premio_cifrado = null, cpf_cifrado = null
   where pp.participante_id in (select pa.id from public.participante pa where pa.perfil_id = p_perfil_id);
  update public.fila_entrada f set estado = 'cancelada'
   where f.estado in ('aguardando', 'ofertada')
     and f.participante_id in (select pa.id from public.participante pa where pa.perfil_id = p_perfil_id);

  update public.perfil p
     set nome = null, nome_curto = 'Participante removido', status = 'excluido'
   where p.id = p_perfil_id;

  delete from public.notificacao n where n.destinatario_id = p_perfil_id;

  if v_auth is not null then
    delete from auth.audit_log_entries a where a.payload ->> 'actor_id' = v_auth::text;
    delete from auth.users u where u.id = v_auth;
  end if;
end;
$$;

revoke execute on function interno.consumir_limite(text, int, interval), interno.limpar_limites(),
  interno.cotas_disponiveis(uuid), interno.apos_publicar(uuid), interno.contagens_cotas(uuid),
  interno.desvincular_titular(uuid)
  from public, anon, authenticated;
grant execute on function interno.consumir_limite(text, int, interval), interno.cotas_disponiveis(uuid) to service_role;

-- Job diário (04:00 de Brasília): apaga janelas de limite com mais de um dia.
select cron.schedule('limpar_limites', '0 7 * * *', 'select interno.limpar_limites()');
