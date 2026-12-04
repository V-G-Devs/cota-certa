-- Versões publicadas pela equipe sobrepõem a versão vigente pela ordem da versão,
-- sem reescrever intervalos existentes. A exclusão GiST continua protegendo cargas legadas.
alter table public.config_loteria
  add column origem_proposta_id uuid unique references public.config_proposta(id),
  drop constraint config_loteria_vigencia_sem_sobreposicao;
alter table public.config_loteria
  add constraint config_loteria_vigencia_sem_sobreposicao
  exclude using gist (modalidade with =, vigencia with &&)
  where (estado = 'publicada' and origem_proposta_id is null);
alter table public.config_proposta add column motivo_publicacao text;

create or replace function interno.config_atual(p_modalidade text)
returns public.config_loteria
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_config public.config_loteria;
begin
  select c.* into v_config from public.config_loteria c
   where c.modalidade = p_modalidade and c.estado = 'publicada' and c.vigencia @> pg_catalog.now()
   order by c.versao desc
   limit 1;
  if not found then
    perform interno.falhar('config_indisponivel', p_modalidade);
  end if;
  return v_config;
end;
$$;

create function public.publicar_configuracao(p_proposta_id uuid, p_motivo text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_operador uuid := public.operador_sql('configuracao');
  v_motivo text := nullif(pg_catalog.btrim(p_motivo), '');
  v_modalidade text;
  v_proposta public.config_proposta;
  v_base public.config_loteria;
  v_id uuid := pg_catalog.gen_random_uuid();
begin
  if v_motivo is null then
    perform interno.falhar('motivo_obrigatorio');
  end if;
  select p.modalidade into v_modalidade from public.config_proposta p where p.id = p_proposta_id;
  if not found then
    perform interno.falhar('proposta_inexistente');
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('config:' || v_modalidade));
  select p.* into v_proposta from public.config_proposta p where p.id = p_proposta_id for update;
  if v_proposta.estado <> 'proposta' then
    perform interno.falhar('proposta_ja_publicada');
  end if;
  select c.* into v_base from public.config_loteria c
   where c.modalidade = v_modalidade order by c.versao desc limit 1;
  if v_base.versao is distinct from v_proposta.versao_base then
    perform interno.falhar('versao_desatualizada');
  end if;
  if v_proposta.sensivel and v_proposta.autor_id = v_operador then
    perform interno.falhar('revisao_exige_outro_operador');
  end if;
  if v_proposta.vigente_desde < lower(v_base.vigencia) then
    perform interno.falhar('vigencia_anterior_a_base');
  end if;

  perform public.validar_config(v_proposta.resultante);
  insert into public.config_loteria
  select c.* from pg_catalog.jsonb_populate_record(null::public.config_loteria,
    v_proposta.resultante || pg_catalog.jsonb_build_object(
      'id', v_id, 'versao', v_base.versao + 1, 'estado', 'publicada', 'publicada_em', pg_catalog.now(),
      'vigencia', pg_catalog.tstzrange(v_proposta.vigente_desde, null), 'motivo', null,
      'origem_proposta_id', p_proposta_id
    )
  ) c;

  update public.config_proposta p
     set estado = 'publicada', publicada_em = pg_catalog.now(), publicada_por = v_operador,
         config_id = v_id, motivo_publicacao = v_motivo
   where p.id = p_proposta_id;
  perform interno.registrar_auditoria_equipe(v_operador, 'configuracao', 'configuracao_publicada',
    'configuracao', p_proposta_id, null, 'ok');
  return v_id;
end;
$$;

revoke execute on function interno.config_atual(text), public.publicar_configuracao(uuid, text)
  from public, anon, authenticated, service_role, cota_equipe;
grant execute on function public.publicar_configuracao(uuid, text) to cota_equipe;
