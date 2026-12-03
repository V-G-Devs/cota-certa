-- F11.1: tabelas de resultado (versionado, no máximo um oficial por concurso),
-- resultado_confirmacao (append-only) e conferencia_jogo, mais hash_resultado e validar_faixas.
-- Não recria equipe_papel, cota_equipe, interno.eh_equipe() nem interno.exigir_papel_equipe() (vêm da F02).

create table public.resultado (
  id uuid primary key default gen_random_uuid(),
  concurso_id uuid not null references public.concurso(id) on delete restrict,
  versao int not null check (versao >= 1),
  estado text not null check (estado in ('provisorio', 'oficial', 'divergente', 'substituido', 'retificado')),
  origem text not null check (origem in ('api_caixa', 'api_comunitaria', 'manual')),
  dezenas smallint[] not null,
  faixas jsonb not null default '{}' check (jsonb_typeof(faixas) = 'object'),
  fonte_hash bytea null check (fonte_hash is null or octet_length(fonte_hash) = 32),
  conteudo_hash bytea not null,
  proposto_por uuid null references public.perfil(id) on delete restrict,
  motivo_divergencia text null check (motivo_divergencia is null or char_length(motivo_divergencia) <= 500),
  criado_em timestamptz not null default now(),
  confirmado_em timestamptz null,
  unique (concurso_id, versao)
);

-- No máximo um resultado oficial vigente por concurso.
create unique index resultado_um_oficial_idx on public.resultado (concurso_id)
  where estado = 'oficial';

create index resultado_concurso_estado_idx on public.resultado (concurso_id, estado, versao desc);

create table public.resultado_confirmacao (
  resultado_id uuid not null references public.resultado(id) on delete restrict,
  operador_id uuid not null references public.perfil(id) on delete restrict,
  conteudo_hash bytea not null,
  confirmado_em timestamptz not null default now(),
  vinculo jsonb not null default '{}' check (jsonb_typeof(vinculo) = 'object'),
  primary key (resultado_id, operador_id)
);

create function interno.resultado_confirmacao_append_only()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform interno.falhar('append_only');
  return null;
end;
$$;

-- FOR EACH STATEMENT bloqueia update/delete/truncate mesmo quando a tabela está vazia.
create trigger resultado_confirmacao_sem_alteracao
  before update or delete on public.resultado_confirmacao
  for each statement execute function interno.resultado_confirmacao_append_only();

create trigger resultado_confirmacao_sem_truncate
  before truncate on public.resultado_confirmacao
  for each statement execute function interno.resultado_confirmacao_append_only();

create table public.conferencia_jogo (
  resultado_id uuid not null references public.resultado(id) on delete restrict,
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  jogo_id uuid not null references public.jogo(id) on delete restrict,
  registro_versao int null check (registro_versao is null or registro_versao >= 1),
  acertos smallint not null check (acertos >= 0),
  contagens jsonb not null check (jsonb_typeof(contagens) = 'object'),
  vale_para_premio boolean not null,
  criado_em timestamptz not null default now(),
  primary key (resultado_id, jogo_id)
);

create index conferencia_jogo_bolao_resultado_idx on public.conferencia_jogo (bolao_id, resultado_id);

-- RLS ligada e acesso direto fechado para todos os papéis de aplicação (leitura e escrita só por RPC).
alter table public.resultado enable row level security;
alter table public.resultado_confirmacao enable row level security;
alter table public.conferencia_jogo enable row level security;

revoke all on public.resultado, public.resultado_confirmacao, public.conferencia_jogo
  from public, anon, authenticated, service_role, cota_equipe;

-- ---------------------------------------------------------------------------------------------
-- Hash canônico do resultado (faixas via JCS da F02; dezenas sempre em ordem crescente).

create function interno.hash_resultado(
  p_concurso_numero int,
  p_dezenas smallint[],
  p_faixas jsonb
)
returns bytea
language sql
immutable
set search_path = ''
as $$
  select extensions.digest(
    pg_catalog.convert_to(
      'resultado-v1|'
      || p_concurso_numero::text
      || '|'
      || coalesce(
           (select pg_catalog.string_agg(d::text, ',' order by d)
              from pg_catalog.unnest(p_dezenas) d),
           ''
         )
      || '|'
      || interno.jcs(coalesce(p_faixas, '{}'::jsonb)),
      'UTF8'
    ),
    'sha256'
  );
$$;

-- Validação das faixas: chaves só sena/quina/quadra; cada objeto com ganhadores (int >= 0),
-- valor_ct (int >= 0 ou null) e base ('bruto' | 'liquido').
create function interno.validar_faixas(p_faixas jsonb)
returns void
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_chave text;
  v_val jsonb;
  v_ganhadores text;
  v_valor_ct text;
  v_base text;
begin
  if p_faixas is null or pg_catalog.jsonb_typeof(p_faixas) <> 'object' then
    perform interno.falhar('faixas_invalidas');
  end if;

  for v_chave, v_val in
    select key, value from pg_catalog.jsonb_each(p_faixas)
  loop
    if v_chave not in ('sena', 'quina', 'quadra') then
      perform interno.falhar('faixas_invalidas', v_chave);
    end if;

    if pg_catalog.jsonb_typeof(v_val) <> 'object' then
      perform interno.falhar('faixas_invalidas', v_chave);
    end if;

    if exists (
      select 1
        from pg_catalog.jsonb_object_keys(v_val) k
       where k not in ('ganhadores', 'valor_ct', 'base')
    ) then
      perform interno.falhar('faixas_invalidas', v_chave);
    end if;

    if not (v_val ? 'ganhadores') or not (v_val ? 'valor_ct') or not (v_val ? 'base') then
      perform interno.falhar('faixas_invalidas', v_chave);
    end if;

    if pg_catalog.jsonb_typeof(v_val -> 'ganhadores') <> 'number' then
      perform interno.falhar('faixas_invalidas', v_chave || '.ganhadores');
    end if;
    v_ganhadores := v_val ->> 'ganhadores';
    if v_ganhadores !~ '^\d+$' or v_ganhadores::numeric > 2147483647 then
      perform interno.falhar('faixas_invalidas', v_chave || '.ganhadores');
    end if;

    if pg_catalog.jsonb_typeof(v_val -> 'valor_ct') <> 'null' then
      if pg_catalog.jsonb_typeof(v_val -> 'valor_ct') <> 'number' then
        perform interno.falhar('faixas_invalidas', v_chave || '.valor_ct');
      end if;
      v_valor_ct := v_val ->> 'valor_ct';
      if v_valor_ct !~ '^\d+$' or v_valor_ct::numeric > 9223372036854775807 then
        perform interno.falhar('faixas_invalidas', v_chave || '.valor_ct');
      end if;
    end if;

    if pg_catalog.jsonb_typeof(v_val -> 'base') <> 'string' then
      perform interno.falhar('faixas_invalidas', v_chave || '.base');
    end if;
    v_base := v_val ->> 'base';
    if v_base not in ('bruto', 'liquido') then
      perform interno.falhar('faixas_invalidas', v_chave || '.base');
    end if;
  end loop;
end;
$$;

revoke execute on function
  interno.resultado_confirmacao_append_only(),
  interno.hash_resultado(int, smallint[], jsonb),
  interno.validar_faixas(jsonb)
  from public, anon, authenticated;

grant execute on function
  interno.hash_resultado(int, smallint[], jsonb),
  interno.validar_faixas(jsonb)
  to service_role;
