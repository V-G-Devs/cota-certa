create table public.config_proposta (
  id uuid primary key default gen_random_uuid(),
  modalidade text not null,
  versao_base int not null,
  alteracoes jsonb not null,
  resultante jsonb not null,
  vigente_desde timestamptz not null,
  motivo text not null,
  sensivel boolean not null,
  autor_id uuid not null,
  estado text not null default 'proposta' check (estado in ('proposta', 'publicada', 'descartada')),
  criada_em timestamptz not null default now(),
  publicada_em timestamptz,
  publicada_por uuid,
  config_id uuid references public.config_loteria(id),
  foreign key (modalidade, versao_base) references public.config_loteria(modalidade, versao)
);

alter table public.config_proposta enable row level security;
revoke all on public.config_proposta from public, anon, authenticated, service_role, cota_equipe;

create function public.validar_config(p_cfg jsonb)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_cfg public.config_loteria;
  v_detail text;
  v_ir jsonb := p_cfg -> 'aliquota_ir_bp';
  v_faixas jsonb := p_cfg -> 'faixas';
begin
  if pg_catalog.jsonb_typeof(p_cfg) is distinct from 'object' then
    perform interno.falhar('valor_invalido');
  end if;
  if pg_catalog.jsonb_typeof(v_ir) is distinct from 'number'
     or (v_ir #>> '{}')::numeric not between 0 and 10000
     or (v_ir #>> '{}')::numeric <> pg_catalog.trunc((v_ir #>> '{}')::numeric) then
    perform interno.falhar('aliquota_invalida');
  end if;
  if pg_catalog.jsonb_typeof(v_faixas) is distinct from 'array' then
    perform interno.falhar('faixas_invalidas');
  end if;
  if pg_catalog.jsonb_array_length(v_faixas) = 0 or exists (
    select 1 from pg_catalog.jsonb_array_elements(v_faixas) f
     where pg_catalog.jsonb_typeof(f -> 'faixa') is distinct from 'string'
        or nullif(pg_catalog.btrim(f ->> 'faixa'), '') is null
        or f -> 'acertos' is null or f -> 'acertos' not in ('4'::jsonb, '5'::jsonb, '6'::jsonb)
  ) or exists (
    select 1 from pg_catalog.jsonb_array_elements(v_faixas) f
     group by f -> 'acertos' having count(*) > 1
  ) then
    perform interno.falhar('faixas_invalidas');
  end if;

  v_cfg := pg_catalog.jsonb_populate_record(null::public.config_loteria, p_cfg);
  perform interno.validar_config(v_cfg);
exception
  when data_exception then
    perform interno.falhar('valor_invalido');
  when sqlstate 'P0001' then
    if sqlerrm <> 'config_invalida' then
      raise;
    end if;
    get stacked diagnostics v_detail = PG_EXCEPTION_DETAIL;
    if v_detail ~ '(politicas_prazo|fechamento|abertura_lotericas|aviso_registro|limite_registro)' then
      perform interno.falhar('prazo_incoerente');
    end if;
    perform interno.falhar('valor_invalido');
end;
$$;

create function public.propor_configuracao(
  p_modalidade text, p_versao_base int, p_alteracoes jsonb, p_vigente_desde timestamptz, p_motivo text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_operador uuid := public.operador_sql('configuracao');
  v_motivo text := nullif(pg_catalog.btrim(p_motivo), '');
  v_base public.config_loteria;
  v_resultante jsonb;
  v_id uuid;
  v_campos text[];
begin
  if v_motivo is null then
    perform interno.falhar('motivo_obrigatorio');
  end if;
  if p_vigente_desde is null or p_vigente_desde < pg_catalog.now() then
    perform interno.falhar('vigencia_no_passado');
  end if;

  select c.* into v_base from public.config_loteria c where c.modalidade = p_modalidade order by c.versao desc limit 1;
  if not found or v_base.versao is distinct from p_versao_base then
    perform interno.falhar('versao_desatualizada');
  end if;

  if pg_catalog.jsonb_typeof(p_alteracoes) is distinct from 'object' then
    perform interno.falhar('valor_invalido');
  end if;
  v_campos := array(select k from pg_catalog.jsonb_object_keys(p_alteracoes) k order by k);
  if v_campos && array['id', 'versao', 'vigencia', 'modalidade', 'estado', 'publicada_em', 'motivo', 'origem_proposta_id'] then
    perform interno.falhar('campo_protegido');
  end if;
  v_resultante := pg_catalog.to_jsonb(v_base);
  if not v_resultante ?& v_campos then
    perform interno.falhar('campo_desconhecido');
  end if;
  v_resultante := v_resultante || p_alteracoes;
  if p_alteracoes ? 'politicas_prazo' then
    if pg_catalog.jsonb_typeof(p_alteracoes -> 'politicas_prazo') is distinct from 'object' then
      perform interno.falhar('prazo_incoerente');
    end if;
    v_resultante := pg_catalog.jsonb_set(v_resultante, '{politicas_prazo}',
      v_base.politicas_prazo || (p_alteracoes -> 'politicas_prazo'));
  end if;

  perform public.validar_config(v_resultante);
  insert into public.config_proposta (modalidade, versao_base, alteracoes, resultante, vigente_desde, motivo, sensivel, autor_id)
  values (p_modalidade, p_versao_base, p_alteracoes, v_resultante, p_vigente_desde, v_motivo,
    v_campos && array['aliquota_ir_bp','preco_base_ct','faixas','politicas_prazo','flags'], v_operador)
  returning id into v_id;
  perform interno.registrar_auditoria_equipe(v_operador, 'configuracao', 'configuracao_proposta',
    'configuracao', v_id, pg_catalog.array_to_string(v_campos, ','), 'ok');
  return v_id;
end;
$$;

revoke execute on function public.validar_config(jsonb),
  public.propor_configuracao(text, int, jsonb, timestamptz, text)
  from public, anon, authenticated, service_role, cota_equipe;
grant execute on function public.validar_config(jsonb),
  public.propor_configuracao(text, int, jsonb, timestamptz, text) to cota_equipe;
