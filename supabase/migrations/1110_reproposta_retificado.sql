-- F11 (revisão): a idempotência de propor_resultado ignora versões retificadas.
-- Antes, voltar ao conteúdo de uma versão que já tinha sido oficial e foi retificada devolvia essa
-- versão retificada, que confirmar_resultado recusa (versao_desatualizada): a equipe não conseguia
-- desfazer uma retificação errada. Agora nasce uma versão nova, com nova dupla confirmação.

create or replace function interno.propor_resultado(
  p_concurso_id uuid,
  p_origem text,
  p_dezenas smallint[],
  p_faixas jsonb,
  p_fonte_hash bytea default null,
  p_operador_id uuid default null,
  p_motivo_divergencia text default null
)
returns public.resultado
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_concurso public.concurso;
  v_cfg public.config_loteria;
  v_faixas jsonb := coalesce(p_faixas, '{}'::jsonb);
  v_dezenas_ord smallint[];
  v_distintas int;
  v_hash bytea;
  v_existente public.resultado;
  v_versao int;
  v_res public.resultado;
  v_motivo text := nullif(pg_catalog.btrim(p_motivo_divergencia), '');
begin
  select c.* into v_concurso
    from public.concurso c
   where c.id = p_concurso_id
   for update;
  if not found then
    perform interno.falhar('concurso_inexistente');
  end if;

  if p_origem is null or p_origem not in ('api_caixa', 'api_comunitaria', 'manual') then
    perform interno.falhar('campo_invalido', 'origem');
  end if;

  if p_origem = 'manual' then
    perform interno.exigir_operador_resultado(p_operador_id);
  elsif pg_catalog.pg_has_role(session_user, 'cota_equipe', 'USAGE') then
    perform interno.falhar('sem_permissao');
  end if;

  perform interno.validar_faixas(v_faixas);

  select cfg.* into v_cfg
    from public.config_loteria cfg
   where cfg.id = v_concurso.config_id;

  if p_dezenas is null
     or pg_catalog.array_ndims(p_dezenas) <> 1
     or pg_catalog.array_length(p_dezenas, 1) <> v_cfg.base then
    perform interno.falhar('resultado_invalido');
  end if;

  if exists (
    select 1
      from pg_catalog.unnest(p_dezenas) d
     where d is null or d < 1 or d > v_cfg.universo
  ) then
    perform interno.falhar('resultado_invalido');
  end if;

  select pg_catalog.count(distinct d)::int,
         pg_catalog.array_agg(d order by d)
    into v_distintas, v_dezenas_ord
    from pg_catalog.unnest(p_dezenas) d;

  if v_distintas <> v_cfg.base then
    perform interno.falhar('resultado_invalido');
  end if;

  v_hash := interno.hash_resultado(v_concurso.numero, v_dezenas_ord, v_faixas);

  select r.* into v_existente
    from public.resultado r
   where r.concurso_id = p_concurso_id
     and r.estado not in ('substituido', 'retificado')
     and r.origem = p_origem
     and r.conteudo_hash = v_hash
     and r.motivo_divergencia is not distinct from v_motivo
   order by r.versao desc
   limit 1;
  if found then
    return v_existente;
  end if;

  if p_origem = 'manual' then
    update public.resultado
       set estado = 'substituido'
     where concurso_id = p_concurso_id
       and origem = 'manual'
       and estado in ('provisorio', 'divergente');
  end if;

  select coalesce(pg_catalog.max(r.versao), 0) + 1
    into v_versao
    from public.resultado r
   where r.concurso_id = p_concurso_id;

  insert into public.resultado (
    concurso_id, versao, estado, origem, dezenas, faixas,
    fonte_hash, conteudo_hash, proposto_por, motivo_divergencia
  )
  values (
    p_concurso_id,
    v_versao,
    'provisorio',
    p_origem,
    v_dezenas_ord,
    v_faixas,
    case when p_origem = 'manual' then null else p_fonte_hash end,
    v_hash,
    case when p_origem = 'manual' then p_operador_id else null end,
    v_motivo
  )
  returning * into v_res;

  if p_origem = 'manual' then
    insert into public.resultado_confirmacao (resultado_id, operador_id, conteudo_hash, vinculo)
    values (
      v_res.id,
      p_operador_id,
      v_hash,
      interno.vinculo_operador(p_operador_id, p_concurso_id)
    );
  end if;

  return v_res;
end;
$$;
