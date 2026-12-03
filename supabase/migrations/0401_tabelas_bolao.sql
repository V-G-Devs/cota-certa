-- F04.1: tabelas da fase (grupo, combinados, convite, histórico da chave Pix), cifra pelo Vault,
-- regras do bolão num único ponto e pontos de extensão das fases seguintes.
-- Segredos do Vault (D-11): `cifra_chave_pix` (chave Pix), `chave_dados_v1` (semente e dados privados).
-- Nunca têm valor em migração: produção cria no Vault (F17); local e CI, pelo seed.sql e pelos testes,
-- sempre com bytes aleatórios.

-- ---------------------------------------------------------------------------------------------
-- Valores aceitos no bolão (a F02 deixou os checks para a F04). Nulo continua aceito em linhas antigas.

alter table public.bolao
  add constraint bolao_cor_check check (cor in ('floresta', 'esmeralda', 'ouro', 'menta')),
  add constraint bolao_modo_pix_check check (modo_pix in ('simples', 'automatico')),
  add constraint bolao_modo_numeros_check check (modo_numeros in ('sugestoes', 'surpresinha', 'manual')),
  add constraint bolao_formato_check check (formato in ('so6', 'equilibrado', 'concentrado')),
  add constraint bolao_canal_registro_check check (canal_registro in ('loterica'));

-- ---------------------------------------------------------------------------------------------
-- Grupo (só ganha uso com a repetição, X18; aqui só o modelo e a FK do bolão).

create table public.grupo (
  id uuid primary key default gen_random_uuid(),
  organizador_id uuid not null references public.perfil(id) on delete restrict,
  nome text not null check (char_length(nome) between 1 and 60),
  criado_em timestamptz not null default now()
);

create index grupo_organizador_idx on public.grupo (organizador_id);

create table public.grupo_membro (
  grupo_id uuid not null references public.grupo(id) on delete restrict,
  perfil_id uuid not null references public.perfil(id) on delete restrict,
  status text not null default 'convidado' check (status in ('convidado', 'ativo', 'saiu')),
  consentido_em timestamptz null,
  primary key (grupo_id, perfil_id)
);

create index grupo_membro_perfil_idx on public.grupo_membro (perfil_id);

alter table public.bolao
  add constraint bolao_grupo_fk foreign key (grupo_id) references public.grupo(id) on delete restrict;

-- ---------------------------------------------------------------------------------------------
-- Combinados versionados (hash = SHA-256 do JCS do conteúdo; F04.5).

create table public.combinado_versao (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  versao int not null check (versao >= 1),
  conteudo jsonb not null,
  hash bytea not null check (octet_length(hash) = 32),
  publicado_em timestamptz not null default now(),
  travado_em timestamptz null,
  unique (bolao_id, versao)
);

-- ---------------------------------------------------------------------------------------------
-- Convite por código (participação; coorganização na F05).

create table public.convite (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  codigo text not null unique check (codigo ~ '^[A-Z0-9]{4,12}$'),
  finalidade text not null default 'participacao' check (finalidade in ('participacao', 'coorganizacao')),
  criado_em timestamptz not null default now(),
  revogado_em timestamptz null,
  expira_em timestamptz null
);

create index convite_ativo_idx on public.convite (bolao_id, finalidade) where revogado_em is null;

-- ---------------------------------------------------------------------------------------------
-- Histórico da chave Pix do recebedor. A chave só existe cifrada; a máscara é o que se mostra.

create table public.chave_pix_historico (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  versao int not null check (versao >= 1),
  tipo text not null check (tipo in ('cpf', 'cnpj', 'celular', 'email', 'aleatoria')),
  chave_cifrada bytea null,
  mascara text not null,
  nome_recebedor text not null,
  conexao_id uuid null,                  -- AbacatePay (F16)
  vigente_desde timestamptz null,        -- nulo até a publicação
  vigente_ate timestamptz null,
  motivo text null,
  criado_em timestamptz not null default now(),
  unique (bolao_id, versao)
);

create unique index chave_pix_historico_corrente_idx on public.chave_pix_historico (bolao_id)
  where vigente_ate is null and vigente_desde is not null;

-- ---------------------------------------------------------------------------------------------
-- RLS e privilégios: nada de escrita do cliente; leitura só do próprio grupo. As demais tabelas
-- são lidas pelas RPCs (projeções), nunca direto.

alter table public.grupo enable row level security;
alter table public.grupo_membro enable row level security;
alter table public.combinado_versao enable row level security;
alter table public.convite enable row level security;
alter table public.chave_pix_historico enable row level security;

revoke all on public.grupo, public.grupo_membro, public.combinado_versao, public.convite, public.chave_pix_historico
  from public, anon, authenticated;
grant select on public.grupo, public.grupo_membro to authenticated;

create policy grupo_organizador on public.grupo
  for select to authenticated
  using (organizador_id = (select p.id from public.perfil p where p.auth_id = auth.uid()));

create policy grupo_membro_organizador on public.grupo_membro
  for select to authenticated
  using (exists (select 1 from public.grupo g
                  where g.id = grupo_membro.grupo_id
                    and g.organizador_id = (select p.id from public.perfil p where p.auth_id = auth.uid())));

-- ---------------------------------------------------------------------------------------------
-- Cifra simétrica (pgp_sym_*) com segredos do Vault. Segredo ausente ou dado de outro segredo →
-- cifra_indisponivel (nunca devolve texto parcial).

create function interno.segredo_cifra(p_nome text)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v text;
begin
  select s.decrypted_secret into v from vault.decrypted_secrets s where s.name = p_nome;
  if v is null or v = '' then
    perform interno.falhar('cifra_indisponivel', p_nome);
  end if;
  return v;
end;
$$;

create function interno.cifrar_com(p_segredo text, p_texto text)
returns bytea
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  if p_texto is null then
    return null;
  end if;
  return extensions.pgp_sym_encrypt(p_texto, interno.segredo_cifra(p_segredo), 'cipher-algo=aes256');
end;
$$;

create function interno.decifrar_com(p_segredo text, p_dado bytea)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_chave text;
begin
  if p_dado is null then
    return null;
  end if;
  v_chave := interno.segredo_cifra(p_segredo);
  begin
    return extensions.pgp_sym_decrypt(p_dado, v_chave);
  exception when others then
    perform interno.falhar('cifra_indisponivel', 'dado não decifra com ' || p_segredo);
  end;
  return null;
end;
$$;

create function interno.cifrar_chave_pix(p_chave text)
returns bytea language sql volatile security definer set search_path = ''
as $$ select interno.cifrar_com('cifra_chave_pix', p_chave); $$;

create function interno.decifrar_chave_pix(p_cifrada bytea)
returns text language sql stable security definer set search_path = ''
as $$ select interno.decifrar_com('cifra_chave_pix', p_cifrada); $$;

create function interno.cifrar(p_texto text)
returns bytea language sql volatile security definer set search_path = ''
as $$ select interno.cifrar_com('chave_dados_v1', p_texto); $$;

create function interno.decifrar(p_dado bytea)
returns text language sql stable security definer set search_path = ''
as $$ select interno.decifrar_com('chave_dados_v1', p_dado); $$;

-- ---------------------------------------------------------------------------------------------
-- Regras do bolão: único lugar que conhece as chaves de politicas_prazo/limites_canal/flags.
-- Instantes como texto ISO com fuso (o da configuração); durações como texto de interval.

create function interno.regras_de_config(p_config public.config_loteria, p_passe boolean, p_abacatepay boolean)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v_pp jsonb := p_config.politicas_prazo;
  v_am jsonb := p_config.limites_canal -> 'amigos';
begin
  -- valida a presença e o formato pelos acessores (config_invalida se faltar)
  perform interno.cfg_instante(p_config, 'fechamento_padrao'), interno.cfg_instante(p_config, 'fechamento_maximo'),
          interno.cfg_instante(p_config, 'abertura_lotericas'), interno.cfg_intervalo(p_config, 'conciliacao_duracao'),
          interno.cfg_intervalo(p_config, 'selo_apos_fechamento'), interno.cfg_intervalo(p_config, 'reserva_validade'),
          interno.cfg_intervalo(p_config, 'oferta_fila_validade'), interno.cfg_intervalo(p_config, 'rascunho_expira');
  return pg_catalog.jsonb_build_object(
    'config_versao_id', p_config.id,
    'fechamento_padrao', v_pp -> 'fechamento_padrao',
    'fechamento_maximo', v_pp -> 'fechamento_maximo',
    'abertura_lotericas', v_pp -> 'abertura_lotericas',
    'conciliacao', interno.cfg_intervalo(p_config, 'conciliacao_duracao')::text,
    'selo', interno.cfg_intervalo(p_config, 'selo_apos_fechamento')::text,
    'reserva', interno.cfg_intervalo(p_config, 'reserva_validade')::text,
    'oferta_fila', interno.cfg_intervalo(p_config, 'oferta_fila_validade')::text,
    'rascunho_expira', interno.cfg_intervalo(p_config, 'rascunho_expira')::text,
    'preco_base_ct', p_config.preco_base_ct,
    'nome_min', (v_am ->> 'nome_min')::int,
    'nome_max', (v_am ->> 'nome_max')::int,
    'cota_min_ct', (v_am ->> 'cota_min_ct')::bigint,
    'total_cotas_max', (v_am ->> 'total_cotas_max')::int,
    'dezenas_max', (v_am ->> 'dezenas_max')::int,
    'participantes_max', (v_am ->> 'participantes_max')::int,
    'cota_padrao_ct', (v_am ->> 'cota_padrao_ct')::bigint,
    'total_cotas_padrao', (v_am ->> 'total_cotas_padrao')::int,
    'max_por_pessoa_padrao', (v_am ->> 'max_por_pessoa_padrao')::int,
    'passe_ligado', coalesce(p_passe, false),
    'abacatepay_beta', coalesce(p_abacatepay, false));
end;
$$;

create function interno.regras_bolao(p_bolao_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select interno.regras_de_config(public.config_vigente(p_bolao_id),
    interno.recurso_ligado(p_bolao_id, 'passe_ligado'), interno.recurso_ligado(p_bolao_id, 'abacatepay_beta'));
$$;

-- Antes de existir o bolão: configuração vigente da modalidade do concurso.
create function interno.regras_concurso(p_concurso_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_modalidade text;
  v_cfg public.config_loteria;
begin
  select c.modalidade into v_modalidade from public.concurso c where c.id = p_concurso_id;
  if not found then
    perform interno.falhar('concurso_indisponivel');
  end if;
  v_cfg := interno.config_atual(v_modalidade);
  return interno.regras_de_config(v_cfg, coalesce((v_cfg.flags ->> 'passe_ligado')::boolean, false),
    coalesce((v_cfg.flags ->> 'abacatepay_beta')::boolean, false));
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Pontos de extensão: as fases seguintes trocam o corpo com create or replace (mesma assinatura),
-- mantendo o que as anteriores faziam.

-- F05 cria as cotas livres aqui, na mesma transação de publicar_bolao.
create function interno.apos_publicar(p_bolao_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  null;
end;
$$;

-- F05/F06 passam a contar reservas e pagamentos.
create function interno.contagens_cotas(p_bolao_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object('livres', coalesce(b.total_cotas, 0), 'reservadas', 0, 'pagas', 0, 'total_pago_ct', 0)
    from public.bolao b where b.id = p_bolao_id;
$$;

create function interno.pendencias_painel(p_bolao_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select '[]'::jsonb;
$$;

-- ---------------------------------------------------------------------------------------------
-- Privilégios: interno.* só para service_role (Edges de serviço) e para as RPCs definer.

revoke execute on function interno.segredo_cifra(text), interno.cifrar_com(text, text), interno.decifrar_com(text, bytea),
  interno.cifrar_chave_pix(text), interno.decifrar_chave_pix(bytea), interno.cifrar(text), interno.decifrar(bytea),
  interno.regras_de_config(public.config_loteria, boolean, boolean), interno.regras_bolao(uuid), interno.regras_concurso(uuid),
  interno.apos_publicar(uuid), interno.contagens_cotas(uuid), interno.pendencias_painel(uuid)
  from public, anon, authenticated;
grant execute on function interno.cifrar_chave_pix(text), interno.decifrar_chave_pix(bytea), interno.cifrar(text),
  interno.decifrar(bytea), interno.regras_bolao(uuid), interno.regras_concurso(uuid), interno.contagens_cotas(uuid),
  interno.pendencias_painel(uuid)
  to service_role;
