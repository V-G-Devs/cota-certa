-- F02.4: configuração da loteria versionada, validada e imutável depois de publicada.
-- Alteração só pelas RPCs da F15 (propor/publicar), nunca por UPDATE direto (D-13.17).
-- Uma versão publicada é congelada no bolão em publicar_bolao (D-13.10).

create extension if not exists btree_gist with schema extensions;

create table public.config_loteria (
  id uuid primary key default gen_random_uuid(),
  modalidade text not null,
  versao int not null,
  vigencia tstzrange not null,
  estado text not null check (estado in ('rascunho', 'publicada')),
  publicada_em timestamptz null,
  motivo text null,
  universo smallint,
  base smallint,
  preco_base_ct bigint,
  faixas jsonb,
  limites_canal jsonb,
  aliquota_ir_bp int,
  limite_resgate_ct bigint,
  prazo_resgate_dias int,
  reserva_min int,
  politicas_prazo jsonb,
  -- único lugar dos interruptores de recurso (reconciliação, item 6; D-07, D-08, D-13.19)
  flags jsonb not null default '{"passe_ligado": false, "abacatepay_beta": false, "otp_whatsapp": false}',
  unique (modalidade, versao),
  constraint config_loteria_vigencia_sem_sobreposicao
    exclude using gist (modalidade with =, vigencia with &&) where (estado = 'publicada')
);

alter table public.config_loteria enable row level security;

revoke all on public.config_loteria from anon, authenticated, service_role;
grant select on public.config_loteria to anon, authenticated, service_role;

create policy config_loteria_publicada on public.config_loteria
  for select to anon, authenticated
  using (estado = 'publicada');

-- ---------------------------------------------------------------------------------------------
-- Validação: config_invalida com detail = regra violada.

create function interno.validar_config(p_config public.config_loteria)
returns void
language plpgsql
stable
set search_path = ''
as $$
declare
  c_instantes constant text[] := array['fechamento_padrao', 'fechamento_maximo', 'abertura_lotericas',
    'aviso_registro_desde', 'alerta_equipe_registro', 'limite_registro'];
  c_duracoes constant text[] := array['conciliacao_duracao', 'selo_apos_fechamento', 'reserva_validade',
    'oferta_fila_validade', 'lembrete_reserva_antes', 'rascunho_expira', 'premio_pendente', 'exclusao_prazo'];
  c_dias constant text[] := array['encerrar_sem_recebi_dias', 'prazo_repasse_dias'];
  c_flags constant text[] := array['passe_ligado', 'abacatepay_beta', 'otp_whatsapp'];
  c_amigos constant text[] := array['nome_min', 'nome_max', 'cota_min_ct', 'total_cotas_max', 'participantes_max',
    'dezenas_min', 'dezenas_max', 'cota_padrao_ct', 'total_cotas_padrao', 'max_por_pessoa_padrao'];
  v_pp jsonb := p_config.politicas_prazo;
  v_am jsonb;
  v_chave text;
  v_val jsonb;
  v_ts timestamptz;
  v_iv interval;
begin
  -- números básicos
  if p_config.universo is null or p_config.base is null or not (p_config.universo > p_config.base and p_config.base > 0) then
    perform interno.falhar('config_invalida', 'universo > base > 0');
  end if;
  if p_config.preco_base_ct is null or p_config.preco_base_ct <= 0 then
    perform interno.falhar('config_invalida', 'preco_base_ct > 0');
  end if;
  if p_config.aliquota_ir_bp is null or p_config.aliquota_ir_bp not between 0 and 10000 then
    perform interno.falhar('config_invalida', '0 <= aliquota_ir_bp <= 10000');
  end if;
  if p_config.prazo_resgate_dias is null or p_config.prazo_resgate_dias <= 0 then
    perform interno.falhar('config_invalida', 'prazo_resgate_dias > 0');
  end if;
  if p_config.reserva_min is null or p_config.reserva_min < 1 then
    perform interno.falhar('config_invalida', 'reserva_min >= 1');
  end if;
  if p_config.limite_resgate_ct is null or p_config.limite_resgate_ct <= 0 then
    perform interno.falhar('config_invalida', 'limite_resgate_ct > 0');
  end if;

  -- faixas
  if p_config.faixas is null or pg_catalog.jsonb_typeof(p_config.faixas) <> 'array'
     or pg_catalog.jsonb_array_length(p_config.faixas) = 0
     or exists (select 1 from pg_catalog.jsonb_array_elements(p_config.faixas) f
                where pg_catalog.jsonb_typeof(f) <> 'object' or not (f ? 'faixa' and f ? 'acertos')) then
    perform interno.falhar('config_invalida', 'faixas: array não vazio de {faixa, acertos}');
  end if;

  -- flags: só booleanos, as três obrigatórias
  if pg_catalog.jsonb_typeof(p_config.flags) is distinct from 'object' then
    perform interno.falhar('config_invalida', 'flags: objeto');
  end if;
  foreach v_chave in array c_flags loop
    if not (p_config.flags ? v_chave) then
      perform interno.falhar('config_invalida', 'flags: falta ' || v_chave);
    end if;
  end loop;
  if exists (select 1 from pg_catalog.jsonb_each(p_config.flags) e where pg_catalog.jsonb_typeof(e.value) <> 'boolean') then
    perform interno.falhar('config_invalida', 'flags: valores booleanos');
  end if;

  -- politicas_prazo
  if pg_catalog.jsonb_typeof(v_pp) is distinct from 'object' then
    perform interno.falhar('config_invalida', 'politicas_prazo: objeto');
  end if;
  foreach v_chave in array c_instantes loop
    v_val := v_pp -> v_chave;
    -- instante ISO 8601 com fuso explícito (Z ou ±hh:mm), para não depender do fuso da sessão
    if v_val is null or pg_catalog.jsonb_typeof(v_val) <> 'string'
       or (v_val #>> '{}') !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2})$' then
      perform interno.falhar('config_invalida', 'politicas_prazo.' || v_chave || ': instante ISO 8601 com fuso');
    end if;
    begin
      v_ts := (v_val #>> '{}')::timestamptz;
    exception when others then
      perform interno.falhar('config_invalida', 'politicas_prazo.' || v_chave || ': instante inválido');
    end;
  end loop;
  foreach v_chave in array c_duracoes loop
    v_val := v_pp -> v_chave;
    if v_val is null or pg_catalog.jsonb_typeof(v_val) <> 'string' then
      perform interno.falhar('config_invalida', 'politicas_prazo.' || v_chave || ': duração');
    end if;
    begin
      v_iv := (v_val #>> '{}')::interval;
    exception when others then
      perform interno.falhar('config_invalida', 'politicas_prazo.' || v_chave || ': duração inválida');
    end;
    if v_iv <= interval '0' then
      perform interno.falhar('config_invalida', 'politicas_prazo.' || v_chave || ' > 0');
    end if;
  end loop;
  foreach v_chave in array c_dias loop
    v_val := v_pp -> v_chave;
    if v_val is null or pg_catalog.jsonb_typeof(v_val) <> 'number'
       or (v_val #>> '{}')::numeric <> pg_catalog.trunc((v_val #>> '{}')::numeric)
       or (v_val #>> '{}')::numeric <= 0 then
      perform interno.falhar('config_invalida', 'politicas_prazo.' || v_chave || ': inteiro > 0');
    end if;
  end loop;

  if interno.cfg_instante(p_config, 'fechamento_padrao') > interno.cfg_instante(p_config, 'fechamento_maximo') then
    perform interno.falhar('config_invalida', 'fechamento_padrao <= fechamento_maximo');
  end if;
  if interno.cfg_intervalo(p_config, 'selo_apos_fechamento') <= interno.cfg_intervalo(p_config, 'conciliacao_duracao') then
    perform interno.falhar('config_invalida', 'selo_apos_fechamento > conciliacao_duracao (D-13.2)');
  end if;
  if interno.cfg_instante(p_config, 'fechamento_maximo') + interno.cfg_intervalo(p_config, 'selo_apos_fechamento')
     > interno.cfg_instante(p_config, 'abertura_lotericas') then
    perform interno.falhar('config_invalida', 'fechamento_maximo + selo_apos_fechamento <= abertura_lotericas (D-13.20)');
  end if;
  if not (interno.cfg_instante(p_config, 'aviso_registro_desde') < interno.cfg_instante(p_config, 'alerta_equipe_registro')
          and interno.cfg_instante(p_config, 'alerta_equipe_registro') < interno.cfg_instante(p_config, 'limite_registro')) then
    perform interno.falhar('config_invalida', 'aviso_registro_desde < alerta_equipe_registro < limite_registro (D-15)');
  end if;

  -- limites do canal amigos
  v_am := p_config.limites_canal -> 'amigos';
  if pg_catalog.jsonb_typeof(v_am) is distinct from 'object' then
    perform interno.falhar('config_invalida', 'limites_canal.amigos: objeto');
  end if;
  foreach v_chave in array c_amigos loop
    v_val := v_am -> v_chave;
    if v_val is null or pg_catalog.jsonb_typeof(v_val) <> 'number'
       or (v_val #>> '{}')::numeric <> pg_catalog.trunc((v_val #>> '{}')::numeric) then
      perform interno.falhar('config_invalida', 'limites_canal.amigos.' || v_chave || ': inteiro');
    end if;
  end loop;
  if not ((v_am ->> 'nome_min')::int >= 1 and (v_am ->> 'nome_min')::int <= (v_am ->> 'nome_max')::int) then
    perform interno.falhar('config_invalida', '1 <= nome_min <= nome_max');
  end if;
  if (v_am ->> 'cota_min_ct')::bigint <= 0 then
    perform interno.falhar('config_invalida', 'cota_min_ct > 0');
  end if;
  if (v_am ->> 'dezenas_min')::int <> p_config.base then
    perform interno.falhar('config_invalida', 'dezenas_min = base');
  end if;
  if not ((v_am ->> 'dezenas_min')::int <= (v_am ->> 'dezenas_max')::int and (v_am ->> 'dezenas_max')::int <= p_config.universo) then
    perform interno.falhar('config_invalida', 'dezenas_min <= dezenas_max <= universo');
  end if;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Acessores de politicas_prazo: chave ausente ou inválida → config_invalida.

create function interno.cfg_intervalo(p_config public.config_loteria, p_chave text)
returns interval
language plpgsql
stable
set search_path = ''
as $$
declare v text := p_config.politicas_prazo ->> p_chave;
begin
  if v is null then
    perform interno.falhar('config_invalida', 'politicas_prazo sem ' || p_chave);
  end if;
  return v::interval;
end;
$$;

create function interno.cfg_instante(p_config public.config_loteria, p_chave text)
returns timestamptz
language plpgsql
stable
set search_path = ''
as $$
declare v text := p_config.politicas_prazo ->> p_chave;
begin
  if v is null then
    perform interno.falhar('config_invalida', 'politicas_prazo sem ' || p_chave);
  end if;
  return v::timestamptz;
end;
$$;

-- Versão publicada vigente agora; nenhuma → config_indisponivel.
create function interno.config_atual(p_modalidade text)
returns public.config_loteria
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v public.config_loteria;
begin
  select c.* into v
    from public.config_loteria c
   where c.modalidade = p_modalidade and c.estado = 'publicada' and c.vigencia @> pg_catalog.now();
  if not found then
    perform interno.falhar('config_indisponivel', p_modalidade);
  end if;
  return v;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Triggers: validação em toda escrita; versão publicada só pode ter a vigência fechada.

create function interno.config_loteria_validar()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform interno.validar_config(new);
  return new;
end;
$$;

create function interno.config_loteria_imutavel()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.estado <> 'publicada' then
    return case when tg_op = 'DELETE' then old else new end;
  end if;
  if tg_op = 'DELETE' then
    perform interno.falhar('config_imutavel', 'versão publicada não se apaga');
  end if;
  -- só o limite superior da vigência pode mudar, e só para encurtar (fechar ao publicar a próxima)
  if (pg_catalog.to_jsonb(new) - 'vigencia') <> (pg_catalog.to_jsonb(old) - 'vigencia')
     or lower(new.vigencia) is distinct from lower(old.vigencia)
     or lower_inc(new.vigencia) <> lower_inc(old.vigencia)
     or upper_inf(new.vigencia)
     or (not upper_inf(old.vigencia) and upper(new.vigencia) > upper(old.vigencia)) then
    perform interno.falhar('config_imutavel', 'versão publicada só pode ter a vigência fechada');
  end if;
  return new;
end;
$$;

create trigger config_loteria_imutavel
  before update or delete on public.config_loteria
  for each row execute function interno.config_loteria_imutavel();

create trigger config_loteria_validar
  before insert or update on public.config_loteria
  for each row execute function interno.config_loteria_validar();

create function interno.config_loteria_sem_truncate()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform interno.falhar('config_imutavel', 'truncate proibido');
  return null;
end;
$$;

create trigger config_loteria_sem_truncate
  before truncate on public.config_loteria
  for each statement execute function interno.config_loteria_sem_truncate();

revoke execute on function interno.validar_config(public.config_loteria), interno.cfg_intervalo(public.config_loteria, text),
  interno.cfg_instante(public.config_loteria, text), interno.config_atual(text), interno.config_loteria_validar(),
  interno.config_loteria_imutavel(), interno.config_loteria_sem_truncate()
  from public, anon, authenticated;
