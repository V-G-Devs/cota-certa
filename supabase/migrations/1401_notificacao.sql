-- F14.1 (antecipada): caixa de avisos (`notificacao`), catálogo de modelos (`modelo_aviso`) e o único
-- caminho de escrita, `interno.enfileirar_aviso` / `interno.enfileirar_aviso_membros` (reconciliação, item 10).
-- Título, corpo e link são renderizados na hora e gravados: o aviso não muda se o modelo mudar depois.
-- Os parâmetros brutos não são guardados; nenhum modelo leva telefone, CPF, chave Pix ou comprovante.

-- ---------------------------------------------------------------------------------------------
-- Catálogo. Texto não é segredo: authenticated lê; escrita só por migração (seed em 1402).

create table public.modelo_aviso (
  tipo text primary key check (tipo ~ '^[a-z][a-z0-9_]*$'),
  titulo text not null,
  corpo text not null,
  link text not null check (link like '/%'),
  envia_push boolean not null default true
);

alter table public.modelo_aviso enable row level security;
revoke all on public.modelo_aviso from public, anon, authenticated, service_role;
grant select on public.modelo_aviso to authenticated, service_role;

create policy modelo_aviso_leitura on public.modelo_aviso
  for select to authenticated
  using (true);

-- ---------------------------------------------------------------------------------------------
-- Caixa de avisos: uma linha por destinatário, deduplicada por (destinatário, tipo, referência).

create table public.notificacao (
  id uuid primary key default gen_random_uuid(),
  destinatario_id uuid not null references public.perfil(id) on delete cascade,
  bolao_id uuid null references public.bolao(id) on delete restrict,
  tipo text not null references public.modelo_aviso(tipo) on delete restrict,
  referencia text not null check (char_length(referencia) between 1 and 200),
  titulo text not null,
  corpo text not null,
  link text not null,
  data_alvo timestamptz not null default now(),
  estado text not null default 'pendente'
    check (estado in ('pendente', 'enviando', 'enviada', 'sem_dispositivo', 'falhou')),
  tentativas int not null default 0 check (tentativas >= 0),
  proxima_tentativa_em timestamptz not null default now(),
  enviada_em timestamptz null,
  lida_em timestamptz null,
  criada_em timestamptz not null default now(),
  constraint notificacao_dedup unique (destinatario_id, tipo, referencia)
);

create index notificacao_destinatario_idx on public.notificacao (destinatario_id, data_alvo desc);
create index notificacao_envio_idx on public.notificacao (estado, proxima_tentativa_em);
create index notificacao_bolao_idx on public.notificacao (bolao_id) where bolao_id is not null;

-- RLS: cada pessoa lê só os próprios avisos. destinatario_id é perfil.id (não auth.uid()).
alter table public.notificacao enable row level security;
revoke all on public.notificacao from public, anon, authenticated, service_role;
grant select on public.notificacao to authenticated;

create policy notificacao_propria on public.notificacao
  for select to authenticated
  using (destinatario_id = (select p.id from public.perfil p where p.auth_id = (select auth.uid())));

-- ---------------------------------------------------------------------------------------------
-- Formatação.

-- 123456 → 'R$ 1.234,56'; negativo → '-R$ 25,50'.
create function interno.formatar_centavos(p_ct bigint)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select case when p_ct < 0 then '-' else '' end
      || 'R$ '
      || pg_catalog.regexp_replace((pg_catalog.abs(p_ct) / 100)::text, '(\d)(?=(\d{3})+$)', '\1.', 'g')
      || ','
      || pg_catalog.lpad((pg_catalog.abs(p_ct) % 100)::text, 2, '0');
$$;

-- Valor de um marcador: chaves `_ct` saem como dinheiro; `_em` (e `_ate`, como conciliacao_ate)
-- como 'dd/MM às HH:mm' no fuso;
-- as demais como texto. Sem valor → parametro_aviso_ausente; valor que não converte → parametro_aviso_invalido.
create function interno.valor_marcador(p_chave text, p_params jsonb, p_fuso text)
returns text
language plpgsql
stable
set search_path = ''
as $$
declare
  v_bruto jsonb := p_params -> p_chave;
  v_texto text := p_params ->> p_chave;
begin
  if v_bruto is null or v_texto is null then
    perform interno.falhar('parametro_aviso_ausente', p_chave);
  end if;
  if p_chave like '%\_ct' then
    if v_texto !~ '^-?\d{1,18}$' then
      perform interno.falhar('parametro_aviso_invalido', p_chave);
    end if;
    return interno.formatar_centavos(v_texto::bigint);
  elsif p_chave like '%\_em' or p_chave like '%\_ate' then
    -- instante ISO 8601 com fuso explícito (Z ou ±hh:mm), para não depender do fuso da sessão
    if v_texto !~ '^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}(:?\d{2})?)$' then
      perform interno.falhar('parametro_aviso_invalido', p_chave);
    end if;
    begin
      return pg_catalog.to_char(v_texto::timestamptz at time zone p_fuso, 'DD/MM "às" HH24:MI');
    exception when others then
      perform interno.falhar('parametro_aviso_invalido', p_chave);
    end;
  end if;
  return v_texto;
end;
$$;

-- Troca cada {chave} pelo valor. Varre da esquerda para a direita: um valor que contém chaves
-- não é substituído de novo.
create function interno.renderizar_aviso(p_texto text, p_params jsonb, p_fuso text)
returns text
language plpgsql
stable
set search_path = ''
as $$
declare
  v_resto text := p_texto;
  v_saida text := '';
  v_m text[];
  v_pos int;
begin
  loop
    v_m := pg_catalog.regexp_match(v_resto, '\{([a-z][a-z0-9_]*)\}');
    exit when v_m is null;
    v_pos := pg_catalog.strpos(v_resto, '{' || v_m[1] || '}');
    v_saida := v_saida || pg_catalog.left(v_resto, v_pos - 1)
            || interno.valor_marcador(v_m[1], coalesce(p_params, '{}'::jsonb), p_fuso);
    v_resto := pg_catalog.substr(v_resto, v_pos + pg_catalog.char_length(v_m[1]) + 2);
  end loop;
  return v_saida || v_resto;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Escrita. Chamadas pelas RPCs das outras fases (security definer, dono postgres), na mesma
-- transação do fato e depois de registrar_evento. Sem EXECUTE para nenhum papel de cliente.

create function interno.enfileirar_aviso(
  p_destinatario uuid,
  p_tipo text,
  p_bolao_id uuid,
  p_referencia text,
  p_params jsonb default '{}',
  p_data_alvo timestamptz default now())
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_modelo public.modelo_aviso;
  v_params jsonb := coalesce(p_params, '{}'::jsonb);
  v_auto jsonb := '{}'::jsonb;
  v_fuso text := 'America/Sao_Paulo';
  v_codigo text;
  v_link text;
  v_id uuid;
begin
  if p_destinatario is null then
    return null;                                   -- cadastro manual sem conta: não há caixa
  end if;
  select m.* into v_modelo from public.modelo_aviso m where m.tipo = p_tipo;
  if not found then
    perform interno.falhar('tipo_aviso_inexistente', coalesce(p_tipo, 'null'));
  end if;
  if p_referencia is null or pg_catalog.btrim(p_referencia) = '' then
    perform interno.falhar('referencia_aviso_ausente');
  end if;
  if pg_catalog.jsonb_typeof(v_params) <> 'object' then
    perform interno.falhar('parametro_aviso_invalido', 'p_params');
  end if;
  if exists (select 1 from pg_catalog.jsonb_object_keys(v_params) k
              where pg_catalog.lower(k) ~ '(telefone|cpf|chave_pix|email|comprovante)') then
    perform interno.falhar('dados_pessoais_no_aviso');
  end if;

  v_link := v_modelo.link;
  if p_bolao_id is not null then
    select pg_catalog.jsonb_build_object(
             'bolao', b.nome,
             'bolao_id', b.id::text,
             'organizador', coalesce(o.nome_curto, pg_catalog.split_part(o.nome, ' ', 1))),
           c.fuso
      into v_auto, v_fuso
      from public.bolao b
      join public.concurso c on c.id = b.concurso_id
      join public.perfil o on o.id = b.organizador_id
     where b.id = p_bolao_id;
    if not found then
      perform interno.falhar('bolao_inexistente');
    end if;
    v_auto := pg_catalog.jsonb_strip_nulls(v_auto);
    -- {codigo}: convite de participação ativo (tabela da F04; resolvida na chamada)
    if not v_params ? 'codigo'
       and (v_modelo.titulo || v_modelo.corpo || v_modelo.link) like '%{codigo}%'
       and pg_catalog.to_regclass('public.convite') is not null then
      -- tabela montada em tempo de execução (só existe a partir da F04)
      execute pg_catalog.format('select c.codigo from %s c
                where c.bolao_id = $1 and c.finalidade = ''participacao'' and c.revogado_em is null
                  and (c.expira_em is null or c.expira_em > pg_catalog.now())
                order by c.criado_em desc limit 1', pg_catalog.to_regclass('public.convite'))
        into v_codigo using p_bolao_id;
      if v_codigo is not null then
        v_auto := v_auto || pg_catalog.jsonb_build_object('codigo', v_codigo);
      end if;
    end if;
    -- sem convite ativo (antes da F04, link revogado ou vencido): o aviso não derruba o fato;
    -- o link cai para a página do bolão
    if not v_params ? 'codigo' and not v_auto ? 'codigo' and v_link like '%{codigo}%' then
      v_link := '/bolao/{bolao_id}';
    end if;
  end if;
  v_params := v_auto || v_params;
  -- valores que entram no link: só [A-Za-z0-9_-] (nada de / ? # nem ..)
  if exists (select 1 from pg_catalog.regexp_matches(v_link, '\{([a-z][a-z0-9_]*)\}', 'g') m
              where v_params ->> m[1] !~ '^[A-Za-z0-9_-]+$') then
    perform interno.falhar('parametro_aviso_invalido', 'link');
  end if;

  insert into public.notificacao (destinatario_id, bolao_id, tipo, referencia, titulo, corpo, link, data_alvo)
  values (p_destinatario, p_bolao_id, p_tipo, p_referencia,
          interno.renderizar_aviso(v_modelo.titulo, v_params, v_fuso),
          interno.renderizar_aviso(v_modelo.corpo, v_params, v_fuso),
          interno.renderizar_aviso(v_link, v_params, v_fuso),
          coalesce(p_data_alvo, pg_catalog.now()))
  on conflict (destinatario_id, tipo, referencia) do nothing
  returning id into v_id;
  return v_id;                                     -- null: já existia (retentativa)
end;
$$;

-- Aviso para os membros do bolão por papel (sem repetir pessoa). 'participante' vem de
-- bolao_papel ativo (a F05 grava o papel na primeira reserva); 'organizador' inclui bolao.organizador_id.
create function interno.enfileirar_aviso_membros(
  p_bolao_id uuid,
  p_tipo text,
  p_referencia text,
  p_params jsonb default '{}',
  p_papeis text[] default array['participante'],
  p_excluir uuid[] default '{}')
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid;
  v_novos int := 0;
begin
  if p_papeis is null or pg_catalog.cardinality(p_papeis) = 0
     or exists (select 1 from pg_catalog.unnest(p_papeis) x(papel)
                 where x.papel is null or x.papel <> all (array['participante', 'organizador', 'coorganizador'])) then
    perform interno.falhar('papel_invalido', pg_catalog.array_to_string(p_papeis, ','));
  end if;
  if not exists (select 1 from public.bolao b where b.id = p_bolao_id) then
    perform interno.falhar('bolao_inexistente');
  end if;
  for v_perfil in
    select distinct m.perfil_id
      from (select bp.perfil_id from public.bolao_papel bp
             where bp.bolao_id = p_bolao_id and bp.ativo and bp.papel = any (p_papeis)
            union
            select b.organizador_id from public.bolao b
             where b.id = p_bolao_id and 'organizador' = any (p_papeis)) m
     where m.perfil_id <> all (coalesce(p_excluir, '{}'::uuid[]))
     order by m.perfil_id
  loop
    if interno.enfileirar_aviso(v_perfil, p_tipo, p_bolao_id, p_referencia, p_params) is not null then
      v_novos := v_novos + 1;
    end if;
  end loop;
  return v_novos;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Privilégios: nenhuma destas é chamável pelo cliente nem pela Edge.

revoke execute on function interno.formatar_centavos(bigint), interno.valor_marcador(text, jsonb, text),
  interno.renderizar_aviso(text, jsonb, text),
  interno.enfileirar_aviso(uuid, text, uuid, text, jsonb, timestamptz),
  interno.enfileirar_aviso_membros(uuid, text, text, jsonb, text[], uuid[])
  from public, anon, authenticated, service_role;
