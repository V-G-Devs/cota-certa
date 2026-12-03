-- F15.2 (antecipada): ocorrência com protocolo, parte privada (relato e dados) fora da fila, trilha de
-- decisões append-only e abertura pelo sistema (F09 `marcar_registro_nao_declarado`, F11, F12, F16).
-- Nada daqui entra na cadeia pública do bolão nem avisa o organizador. Leitura só por RPC (F15.3, F15.5).

create table public.ocorrencia (
  id uuid primary key default gen_random_uuid(),
  protocolo text not null unique check (protocolo ~ '^OC-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$'),
  bolao_id uuid null references public.bolao(id) on delete restrict,
  autor_id uuid null references public.perfil(id) on delete set null,
  origem text not null check (origem in ('membro', 'sistema', 'suporte')),
  tipo text not null,
  estado text not null default 'recebida' check (estado in ('recebida', 'em_triagem', 'em_analise', 'encerrada', 'arquivada')),
  prioridade text not null default 'normal' check (prioridade in ('normal', 'alta', 'critica')),
  responsavel_id uuid null references public.perfil(id) on delete set null,
  versao int not null default 1 check (versao >= 1),
  criada_em timestamptz not null default now(),
  atualizada_em timestamptz not null default now(),
  constraint ocorrencia_tipo_check check (tipo in ('denuncia_troca_pix', 'denuncia_organizador', 'denuncia_pagamento',
    'denuncia_premio', 'denuncia_outro', 'denuncia', 'registro_nao_declarado', 'alerta_montado', 'resultado_equipe',
    'pagamento_divergente', 'repasse_contestado', 'financeira', 'webhook_quarentena', 'privacidade_exportacao',
    'privacidade_excecao')),
  -- o sistema nunca tem autor
  constraint ocorrencia_sistema_sem_autor_check check (origem <> 'sistema' or autor_id is null)
);

create index ocorrencia_fila_idx on public.ocorrencia (estado, prioridade, criada_em);
create index ocorrencia_abertas_idx on public.ocorrencia (bolao_id, tipo) where estado not in ('encerrada', 'arquivada');
create index ocorrencia_autor_idx on public.ocorrencia (autor_id, criada_em) where autor_id is not null;

-- Denúncia de membro nasce com autor. Checado só na criação: a exclusão de conta (F15.12) zera o
-- autor depois (on delete set null) sem violar nada.
create function interno.ocorrencia_na_criacao()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.origem = 'membro' and new.autor_id is null then
    raise exception using errcode = '23514', message = 'ocorrencia_membro_sem_autor';
  end if;
  return new;
end;
$$;

create function interno.ocorrencia_tocar()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.atualizada_em := pg_catalog.now();
  return new;
end;
$$;

create trigger ocorrencia_na_criacao
  before insert on public.ocorrencia
  for each row execute function interno.ocorrencia_na_criacao();
create trigger ocorrencia_atualizada_em
  before update on public.ocorrencia
  for each row execute function interno.ocorrencia_tocar();

-- Relato e dados fora da tabela da fila.
create table public.ocorrencia_privado (
  ocorrencia_id uuid primary key references public.ocorrencia(id) on delete restrict,
  relato text null check (char_length(relato) <= 2000),
  dados jsonb not null default '{}' check (jsonb_typeof(dados) = 'object')
);

-- Trilha de decisões: append-only (mesmo gatilho da auditoria).
create table public.ocorrencia_decisao (
  id bigint generated always as identity primary key,
  ocorrencia_id uuid not null references public.ocorrencia(id) on delete restrict,
  versao int not null check (versao >= 1),
  operador_id uuid not null,               -- perfil.id opaco (sobrevive à exclusão de conta)
  estado_anterior text not null check (estado_anterior in ('recebida', 'em_triagem', 'em_analise', 'encerrada', 'arquivada')),
  estado_novo text not null check (estado_novo in ('recebida', 'em_triagem', 'em_analise', 'encerrada', 'arquivada')),
  nota_interna text null check (char_length(nota_interna) <= 2000),
  motivo text not null check (char_length(motivo) between 1 and 500),
  decidido_em timestamptz not null default now(),
  unique (ocorrencia_id, versao)
);

create trigger ocorrencia_decisao_imutavel
  before update or delete on public.ocorrencia_decisao
  for each row execute function interno.auditoria_imutavel();
create trigger ocorrencia_decisao_sem_truncate
  before truncate on public.ocorrencia_decisao
  for each statement execute function interno.auditoria_imutavel();

-- RLS ligada e sem política: nenhum papel de aplicação lê ou escreve direto.
alter table public.ocorrencia enable row level security;
alter table public.ocorrencia_privado enable row level security;
alter table public.ocorrencia_decisao enable row level security;
revoke all on public.ocorrencia, public.ocorrencia_privado, public.ocorrencia_decisao
  from public, anon, authenticated, service_role, cota_equipe;

-- ---------------------------------------------------------------------------------------------
-- Protocolo: 'OC-XXXX-XXXX' no alfabeto Crockford base32 (sem I, L, O, U). 256 é múltiplo de 32:
-- cada byte aleatório vira um símbolo sem viés. Repete se colidir.
create function public.gerar_protocolo()
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_alfabeto constant text := '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  v_bytes bytea;
  v_txt text;
  i int;
begin
  loop
    v_bytes := extensions.gen_random_bytes(8);
    v_txt := '';
    for i in 0..7 loop
      v_txt := v_txt || pg_catalog.substr(v_alfabeto, (pg_catalog.get_byte(v_bytes, i) % 32) + 1, 1);
    end loop;
    v_txt := 'OC-' || pg_catalog.left(v_txt, 4) || '-' || pg_catalog.right(v_txt, 4);
    exit when not exists (select 1 from public.ocorrencia o where o.protocolo = v_txt);
  end loop;
  return v_txt;
end;
$$;

-- Abertura pelo sistema: sem autor; idempotente por (bolão, tipo) enquanto houver ocorrência do
-- sistema não encerrada (devolve a existente). Nunca reaproveita denúncia de membro (o membro veria o
-- protocolo). Registra a abertura na trilha da equipe só com o id opaco.
-- Chamada direta por um login da equipe (cota_equipe): exige papel vigente e ausência de conflito de
-- interesse, e a trilha grava o operador de verdade (ninguém se passa pelo sistema).
create function interno.abrir_ocorrencia_sistema(p_bolao_id uuid, p_tipo text, p_prioridade text, p_dados jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_dados jsonb := coalesce(p_dados, '{}'::jsonb);
  v_operador uuid;
  v_papel text := 'sistema';
  v_id uuid;
begin
  if p_tipo is null or p_tipo <> all (array['denuncia_troca_pix', 'denuncia_organizador', 'denuncia_pagamento',
      'denuncia_premio', 'denuncia_outro', 'denuncia', 'registro_nao_declarado', 'alerta_montado', 'resultado_equipe',
      'pagamento_divergente', 'repasse_contestado', 'financeira', 'webhook_quarentena', 'privacidade_exportacao',
      'privacidade_excecao']) then
    perform interno.falhar('tipo_invalido', coalesce(p_tipo, 'null'));
  end if;
  if p_prioridade is null or p_prioridade <> all (array['normal', 'alta', 'critica']) then
    perform interno.falhar('prioridade_invalida', coalesce(p_prioridade, 'null'));
  end if;
  if pg_catalog.jsonb_typeof(v_dados) <> 'object' then
    perform interno.falhar('dados_invalidos');
  end if;
  if p_bolao_id is not null and not exists (select 1 from public.bolao b where b.id = p_bolao_id) then
    perform interno.falhar('bolao_inexistente');
  end if;

  if pg_catalog.pg_has_role(session_user, 'cota_equipe', 'USAGE') then
    if not interno.eh_equipe() then
      perform interno.falhar('sem_permissao', 'equipe');
    end if;
    select e.perfil_id into v_operador
      from public.equipe_papel e
     where e.db_role = session_user::text and e.ativo and e.revogado_em is null
     limit 1;
    v_papel := 'equipe';
    if p_bolao_id is not null then
      perform interno.exigir_sem_conflito(v_operador, p_bolao_id);
    end if;
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('ocorrencia:' || coalesce(p_bolao_id::text, '-') || ':' || p_tipo));
  select o.id into v_id
    from public.ocorrencia o
   where o.bolao_id is not distinct from p_bolao_id and o.tipo = p_tipo and o.origem = 'sistema'
     and o.estado not in ('encerrada', 'arquivada')
   order by o.criada_em
   limit 1;
  if v_id is not null then
    return v_id;
  end if;

  insert into public.ocorrencia (protocolo, bolao_id, origem, tipo, prioridade)
  values (public.gerar_protocolo(), p_bolao_id, 'sistema', p_tipo, p_prioridade)
  returning id into v_id;
  insert into public.ocorrencia_privado (ocorrencia_id, relato, dados) values (v_id, null, v_dados);
  perform interno.registrar_auditoria_equipe(v_operador, v_papel, 'ocorrencia_aberta', 'ocorrencia:' || p_tipo, v_id, null, 'ok');
  return v_id;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Privilégios: a Edge (service_role) e a equipe pelo SQL (cota_equipe) abrem pelo sistema; o membro
-- abre pela RPC da F15.3. gerar_protocolo e os gatilhos só pelo dono.

revoke execute on function public.gerar_protocolo(), interno.ocorrencia_na_criacao(), interno.ocorrencia_tocar(),
  interno.abrir_ocorrencia_sistema(uuid, text, text, jsonb)
  from public, anon, authenticated, service_role, cota_equipe;
grant execute on function interno.abrir_ocorrencia_sistema(uuid, text, text, jsonb) to service_role, cota_equipe;
