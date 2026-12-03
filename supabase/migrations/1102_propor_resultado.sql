-- F11.2: autorização única de operador de resultado, vínculo do operador com bolões do concurso
-- e interno.propor_resultado (API e manual) com validação, ordenação, versões e idempotência.

create function interno.exigir_operador_resultado(p_operador_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_role_claim text;
begin
  if p_operador_id is null then
    perform interno.falhar('sem_permissao');
  end if;

  -- Caminho SQL da equipe (login próprio membro de cota_equipe): nunca pode usar claims forjados.
  if pg_catalog.pg_has_role(session_user, 'cota_equipe', 'USAGE') then
    perform interno.exigir_papel_equipe('resultado');
    if not exists (
      select 1
        from public.equipe_papel e
       where e.perfil_id = p_operador_id
         and e.db_role = session_user::text
         and e.papel = 'resultado'
         and e.ativo
         and e.revogado_em is null
    ) then
      perform interno.falhar('sem_permissao');
    end if;
    return;
  end if;

  -- Caminho da Edge (claims com role = 'service_role'; operador extraído do JWT pela Edge).
  v_role_claim := coalesce(
    nullif(pg_catalog.current_setting('request.jwt.claims', true), '')::jsonb ->> 'role',
    ''
  );
  if v_role_claim = 'service_role' then
    perform interno.exigir_papel_equipe(p_operador_id, 'resultado');
    return;
  end if;

  perform interno.falhar('sem_permissao');
end;
$$;

-- Conta bolões do concurso em que o operador é organizador, co-organizador ou participante (D-14.7).
create function interno.vinculo_operador(p_operador_id uuid, p_concurso_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_boloes int;
begin
  select pg_catalog.count(distinct b.id)::int
    into v_boloes
    from public.bolao b
   where b.concurso_id = p_concurso_id
     and (
       b.organizador_id = p_operador_id
       or exists (
         select 1
           from public.bolao_papel bp
          where bp.bolao_id = b.id
            and bp.perfil_id = p_operador_id
            and bp.ativo
            and bp.papel in ('organizador', 'coorganizador', 'participante')
       )
       or exists (
         select 1
           from public.participante p
          where p.bolao_id = b.id
            and p.perfil_id = p_operador_id
            and p.status = 'ativo'
       )
     );

  return pg_catalog.jsonb_build_object(
    'tem_vinculo', v_boloes > 0,
    'boloes', v_boloes
  );
end;
$$;

create function interno.propor_resultado(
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

  -- Idempotência: versão não substituída com mesma origem e mesmo conteudo_hash.
  select r.* into v_existente
    from public.resultado r
   where r.concurso_id = p_concurso_id
     and r.estado <> 'substituido'
     and r.origem = p_origem
     and r.conteudo_hash = v_hash
   order by r.versao desc
   limit 1;
  if found then
    return v_existente;
  end if;

  -- Edição manual substitui propostas manuais anteriores em provisorio/divergente (reinicia dupla confirmação).
  -- Proposta da API nunca substitui uma manual; e propostas da API ficam preservadas para detecção de divergência (L-43).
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

  -- O proponente conta como primeira confirmação (L-70), com o vínculo registrado (D-14.7).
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

revoke execute on function
  interno.exigir_operador_resultado(uuid),
  interno.vinculo_operador(uuid, uuid),
  interno.propor_resultado(uuid, text, smallint[], jsonb, bytea, uuid, text)
  from public, anon, authenticated;

grant execute on function
  interno.exigir_operador_resultado(uuid),
  interno.vinculo_operador(uuid, uuid),
  interno.propor_resultado(uuid, text, smallint[], jsonb, bytea, uuid, text)
  to service_role, cota_equipe;
