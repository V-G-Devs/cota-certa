-- F11.3: dupla confirmação sobre o mesmo hash (interno.confirmar_resultado) e alerta à equipe
-- (interno.alertar_equipe_resultado). Avisos só via interno.enfileirar_aviso; ocorrência via
-- interno.abrir_ocorrencia_sistema. O modelo alerta_resultado_equipe é semeado em 1492_modelo_aviso_f11.sql
-- porque public.modelo_aviso nasce em 1401.

-- Ajusta idempotência de propor_resultado para distinguir motivo_divergencia (ex.: reproposta após divergência).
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
     and r.estado <> 'substituido'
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

create function interno.alertar_equipe_resultado(
  p_concurso_id uuid,
  p_motivo text,
  p_bolao_id uuid default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_texto text;
  v_perfil uuid;
  v_ref text;
begin
  v_texto := case p_motivo
    when 'fontes_divergentes' then 'As fontes de resultado divergiram.'
    when 'sem_resultado_api' then 'Nenhum resultado chegou das APIs.'
    when 'api_manual_divergem' then 'O resultado manual divergiu da API.'
    when 'retificacao_apos_rateio' then 'O resultado foi retificado depois do rateio.'
    else null
  end;

  if v_texto is null then
    perform interno.falhar('campo_invalido', 'motivo');
  end if;

  v_ref := 'concurso:' || p_concurso_id::text || ':alerta:' || p_motivo;

  for v_perfil in
    select distinct e.perfil_id
      from public.equipe_papel e
     where e.papel = 'resultado'
       and e.ativo
       and e.revogado_em is null
     order by e.perfil_id
  loop
    perform interno.enfileirar_aviso(
      v_perfil,
      'alerta_resultado_equipe',
      p_bolao_id,
      v_ref,
      pg_catalog.jsonb_build_object('motivo', v_texto)
    );
  end loop;

  perform interno.abrir_ocorrencia_sistema(
    p_bolao_id,
    'resultado_equipe',
    'critica',
    pg_catalog.jsonb_build_object(
      'concurso_id', p_concurso_id,
      'motivo', p_motivo
    )
  );
end;
$$;

create function interno.confirmar_resultado(
  p_resultado_id uuid,
  p_operador_id uuid,
  p_dezenas smallint[],
  p_faixas jsonb
)
returns public.resultado
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_res public.resultado;
  v_concurso public.concurso;
  v_faixas jsonb := coalesce(p_faixas, '{}'::jsonb);
  v_hash bytea;
  v_confirmacoes int;
begin
  perform interno.exigir_operador_resultado(p_operador_id);

  select r.* into v_res
    from public.resultado r
   where r.id = p_resultado_id;
  if not found then
    perform interno.falhar('resultado_inexistente');
  end if;

  select c.* into v_concurso
    from public.concurso c
   where c.id = v_res.concurso_id
   for update;

  select r.* into v_res
    from public.resultado r
   where r.id = p_resultado_id;

  if v_res.estado in ('substituido', 'retificado', 'oficial') then
    perform interno.falhar('versao_desatualizada');
  end if;

  perform interno.validar_faixas(v_faixas);

  if p_dezenas is null or pg_catalog.array_ndims(p_dezenas) <> 1 then
    perform interno.falhar('conteudo_diferente');
  end if;

  v_hash := interno.hash_resultado(v_concurso.numero, p_dezenas, v_faixas);
  if v_hash is distinct from v_res.conteudo_hash then
    perform interno.falhar('conteudo_diferente');
  end if;

  if exists (
    select 1
      from public.resultado_confirmacao rc
     where rc.resultado_id = p_resultado_id
       and rc.operador_id = p_operador_id
  ) then
    perform interno.falhar('operador_repetido');
  end if;

  insert into public.resultado_confirmacao (resultado_id, operador_id, conteudo_hash, vinculo)
  values (
    p_resultado_id,
    p_operador_id,
    v_hash,
    interno.vinculo_operador(p_operador_id, v_res.concurso_id)
  );

  select pg_catalog.count(*)::int
    into v_confirmacoes
    from public.resultado_confirmacao rc
   where rc.resultado_id = p_resultado_id;

  if v_confirmacoes >= 2 then
    -- Divergência API x manual sem motivo explícito mantém divergente e alerta a equipe (L-43).
    if v_res.motivo_divergencia is null
       and exists (
         select 1
           from public.resultado r2
          where r2.concurso_id = v_res.concurso_id
            and r2.origem like 'api_%'
            and r2.estado <> 'substituido'
            and r2.conteudo_hash <> v_res.conteudo_hash
       ) then
      update public.resultado
         set estado = 'divergente'
       where id = v_res.id
      returning * into v_res;

      perform interno.alertar_equipe_resultado(v_res.concurso_id, 'api_manual_divergem');
    else
      update public.resultado
         set estado = 'retificado'
       where concurso_id = v_res.concurso_id
         and estado = 'oficial'
         and id <> v_res.id;

      update public.resultado
         set estado = 'oficial',
             confirmado_em = interno.agora()
       where id = v_res.id
      returning * into v_res;
    end if;
  end if;

  return v_res;
end;
$$;

revoke execute on function
  interno.alertar_equipe_resultado(uuid, text, uuid),
  interno.confirmar_resultado(uuid, uuid, smallint[], jsonb)
  from public, anon, authenticated;

grant execute on function
  interno.alertar_equipe_resultado(uuid, text, uuid),
  interno.confirmar_resultado(uuid, uuid, smallint[], jsonb)
  to service_role, cota_equipe;
