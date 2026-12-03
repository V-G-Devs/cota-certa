-- F06.10: listar_pessoas por papel (D-14.3, D-13.27), interno.url_publica e gerar_texto_lembrete (D05).

create function interno.url_publica()
returns text
language sql
stable
set search_path = ''
as $$
  select coalesce(nullif(pg_catalog.current_setting('app.url_publica', true), ''), 'https://cotacerta.app');
$$;

create function public.listar_pessoas(
  p_bolao_id uuid,
  p_filtro text default 'todos'
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_chave_vig_id uuid;
  v_cotas_pagas int;
  v_valor_pago_ct bigint;
  v_informados int;
  v_pessoas jsonb;
  v_pagos jsonb;
  v_eh_org boolean;
begin
  if p_filtro is null or p_filtro not in ('todos', 'informados', 'reservados', 'pagos', 'divergentes', 'verificacao') then
    perform interno.falhar('campo_invalido');
  end if;

  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador', 'participante']);

  select x.* into b from public.bolao x where x.id = p_bolao_id;

  select pg_catalog.count(*) filter (where c.estado = 'paga')::int,
         coalesce(pg_catalog.sum(c.valor_ct) filter (where c.estado = 'paga'), 0)::bigint
    into v_cotas_pagas, v_valor_pago_ct
    from public.cota c
   where c.bolao_id = p_bolao_id;

  v_eh_org := interno.tem_papel(p_bolao_id, array['organizador']);

  if not v_eh_org then
    -- Visão de membro (co-organizador e participante): só pagos, sem telefone, valor ou txid (D-14.3).
    select coalesce(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'nome_curto', t.nome_curto,
          'cotas_pagas', t.cotas_pagas
        )
        order by t.nome_curto, t.participante_id
      ),
      '[]'::jsonb
    )
      into v_pagos
      from (
        select pa.id as participante_id,
               pa.nome_curto,
               pg_catalog.count(c.id)::int as cotas_pagas
          from public.cota c
          join public.participante pa on pa.id = c.titular_id
         where c.bolao_id = p_bolao_id
           and c.estado = 'paga'
         group by pa.id, pa.nome_curto
      ) t;

    return pg_catalog.jsonb_build_object(
      'visao', 'membro',
      'resumo', pg_catalog.jsonb_build_object(
        'cotas_pagas', v_cotas_pagas,
        'total_cotas', b.total_cotas
      ),
      'pagos', v_pagos
    );
  end if;

  -- Visão do organizador: uma linha por reserva relevante, com telefone completo (D-14.3).
  select k.id into v_chave_vig_id
    from public.chave_pix_historico k
   where k.bolao_id = p_bolao_id
     and k.vigente_desde is not null
     and k.vigente_ate is null
   order by k.versao desc
   limit 1;

  with base as (
    select
      r.id as reserva_id,
      pa.id as participante_id,
      pa.nome_curto,
      (pa.perfil_id is not distinct from b.organizador_id) as eh_organizador,
      u.phone as telefone,
      coalesce(
        (select pg_catalog.array_agg(c.numero order by c.numero)
           from public.cota c where c.reserva_id = r.id),
        '{}'::int[]
      ) as cotas,
      coalesce(
        (select pg_catalog.array_agg(c.id order by c.numero)
           from public.cota c where c.reserva_id = r.id),
        '{}'::uuid[]
      ) as cota_ids,
      r.total_ct as valor_ct,
      p_ult.txid,
      p_ult.meio,
      r.expira_em,
      case
        when r.estado = 'desistente' then 'desistente'
        when p_ult.estado = 'confirmado' then
          case p_ult.meio
            when 'dinheiro' then 'dinheiro'
            when 'autodeclarado' then 'autodeclarada'
            else 'pago'
          end
        when p_ult.estado = 'verificacao_pendente' then 'verificacao_pendente'
        when p_ult.estado = 'nao_localizado' then 'nao_localizado'
        when p_ult.estado = 'divergente' then 'divergente'
        when p_ult.estado = 'informado' then 'informado'
        else 'reservada'
      end as estado_exibicao,
      (p_ant.id is not null) as possivel_chave_antiga,
      p_ant.mascara as mascara_chave_antiga,
      (select a.id from public.ajuste_cota a
        where a.reserva_id = r.id and a.estado in ('pendente', 'parcial')
        order by a.criado_em desc limit 1) as ajuste_pendente_id
    from public.reserva r
    join public.participante pa on pa.id = r.participante_id
    left join public.perfil pf on pf.id = pa.perfil_id
    left join auth.users u on u.id = pf.auth_id
    left join lateral (
      select p.txid, p.meio, p.estado
        from public.pagamento p
       where p.reserva_id = r.id
         and p.estado not in ('cancelado', 'expirado')
       order by
         case p.estado
           when 'confirmado' then 1
           when 'verificacao_pendente' then 2
           when 'divergente' then 3
           when 'informado' then 4
           when 'nao_localizado' then 5
           else 6
         end,
         p.criado_em desc, p.id desc
       limit 1
    ) p_ult on true
    left join lateral (
      select p.id, k.mascara
        from public.pagamento p
        join public.chave_pix_historico k on k.id = p.recebedor_versao_id
       where p.reserva_id = r.id
         and p.estado not in ('cancelado', 'expirado')
         and v_chave_vig_id is not null
         and p.recebedor_versao_id <> v_chave_vig_id
       order by p.criado_em desc, p.id desc
       limit 1
    ) p_ant on true
    where r.bolao_id = p_bolao_id
      and (
        r.estado in ('ativa', 'desistente', 'convertida')
        or exists (
          select 1 from public.pagamento px
           where px.reserva_id = r.id and px.estado in ('verificacao_pendente', 'nao_localizado')
        )
        or exists (
          select 1 from public.ajuste_cota ax
           where ax.reserva_id = r.id and ax.estado in ('pendente', 'parcial')
        )
      )
  )
  select
    (select pg_catalog.count(*)::int from base where estado_exibicao = 'informado'),
    coalesce(
      (select pg_catalog.jsonb_agg(
         pg_catalog.jsonb_build_object(
           'participante_id', x.participante_id,
           'reserva_id', x.reserva_id,
           'nome_curto', x.nome_curto,
           'telefone', x.telefone,
           'cotas', pg_catalog.to_jsonb(x.cotas),
           'cota_ids', pg_catalog.to_jsonb(x.cota_ids),
           'eh_organizador', x.eh_organizador,
           'valor_ct', x.valor_ct,
           'txid', x.txid,
           'estado_exibicao', x.estado_exibicao,
           'meio', x.meio,
           'expira_em', x.expira_em,
           'possivel_chave_antiga', x.possivel_chave_antiga,
           'mascara_chave_antiga', x.mascara_chave_antiga,
           'ajuste_pendente_id', x.ajuste_pendente_id
         )
         order by
           case x.estado_exibicao
             when 'informado' then 1
             when 'divergente' then 2
             when 'verificacao_pendente' then 3
             when 'reservada' then 4
             else 5
           end,
           x.nome_curto,
           x.reserva_id
       )
       from base x
       where p_filtro = 'todos'
          or (p_filtro = 'informados' and x.estado_exibicao = 'informado')
          or (p_filtro = 'reservados' and x.estado_exibicao = 'reservada')
          or (p_filtro = 'pagos' and x.estado_exibicao in ('pago', 'dinheiro', 'autodeclarada'))
          or (p_filtro = 'divergentes' and x.estado_exibicao = 'divergente')
          or (p_filtro = 'verificacao' and x.estado_exibicao in ('verificacao_pendente', 'nao_localizado'))
      ),
      '[]'::jsonb
    )
    into v_informados, v_pessoas;

  return pg_catalog.jsonb_build_object(
    'visao', 'organizador',
    'resumo', pg_catalog.jsonb_build_object(
      'cotas_pagas', v_cotas_pagas,
      'total_cotas', b.total_cotas,
      'valor_pago_ct', v_valor_pago_ct,
      'informados', v_informados
    ),
    'pessoas', v_pessoas
  );
end;
$$;

comment on function public.listar_pessoas(uuid, text) is 'rpc:autenticado';

create function public.gerar_texto_lembrete(
  p_bolao_id uuid,
  p_incluir_pagos boolean default false
)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_fuso text;
  v_codigo text;
  v_pagas int;
  v_faltam int;
  v_url text;
  v_data_fmt text;
  v_lista text;
  v_texto text;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador']);

  select x.* into b from public.bolao x where x.id = p_bolao_id;
  select coalesce(cn.fuso, 'America/Sao_Paulo') into v_fuso
    from public.concurso cn where cn.id = b.concurso_id;

  select c.codigo into v_codigo
    from public.convite c
   where c.bolao_id = p_bolao_id
     and c.finalidade = 'participacao'
     and c.revogado_em is null
     and (c.expira_em is null or c.expira_em > pg_catalog.now())
   order by c.criado_em desc
   limit 1;

  select pg_catalog.count(*)::int into v_pagas
    from public.cota c
   where c.bolao_id = p_bolao_id and c.estado = 'paga';

  v_faltam := greatest(coalesce(b.total_cotas, 0) - v_pagas, 0);
  v_url := interno.url_publica() || '/b/' || coalesce(v_codigo, '');

  if v_faltam = 0 then
    return 'Todas as cotas do ' || b.nome || ' já foram pagas! Acompanhe: ' || v_url;
  end if;

  v_data_fmt := pg_catalog.to_char(b.fecha_em at time zone v_fuso, 'DD/MM "às" HH24:MI');
  v_texto := v_pagas::text || ' de ' || b.total_cotas::text || ' cotas pagas no ' || b.nome
    || '. Faltam ' || v_faltam::text || ' cotas e fecha em ' || v_data_fmt || '.';

  if coalesce(p_incluir_pagos, false) then
    select pg_catalog.string_agg(t.nome_curto || ' (' || t.cnt::text || ')', ', ' order by t.nome_curto, t.id)
      into v_lista
      from (
        select pa.id, pa.nome_curto, pg_catalog.count(c.id)::int as cnt
          from public.cota c
          join public.participante pa on pa.id = c.titular_id
         where c.bolao_id = p_bolao_id and c.estado = 'paga'
         group by pa.id, pa.nome_curto
      ) t;
    if v_lista is not null then
      v_texto := v_texto || ' Já pagaram: ' || v_lista || '.';
    end if;
  end if;

  return v_texto || ' Reserve ou acompanhe: ' || v_url;
end;
$$;

comment on function public.gerar_texto_lembrete(uuid, boolean) is 'rpc:autenticado';

revoke execute on function interno.url_publica() from public, anon, authenticated;
grant execute on function interno.url_publica() to service_role;

revoke execute on function
  public.listar_pessoas(uuid, text),
  public.gerar_texto_lembrete(uuid, boolean)
  from public, anon, authenticated;
grant execute on function
  public.listar_pessoas(uuid, text),
  public.gerar_texto_lembrete(uuid, boolean)
  to authenticated;
