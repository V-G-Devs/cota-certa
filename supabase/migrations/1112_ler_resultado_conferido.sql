-- F11 (revisão): ler_resultado_bolao devolve "conferido" (a versão mostrada já foi aplicada a este bolão
-- no estado em que está). G02 usa para mostrar "Conferindo os jogos" em vez de "Não foi dessa vez" no
-- intervalo entre a dupla confirmação (ou a chegada da provisória) e a conferência do bolão.

create or replace function public.ler_resultado_bolao(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_bolao public.bolao;
  v_concurso public.concurso;
  v_lista public.lista_jogos;
  v_fech public.fechamento;
  v_res public.resultado;
  v_tem_resultado boolean := false;
  v_conferido boolean := false;
  v_nao_declarado boolean;
  v_jogos_registrados int := 0;
  v_jogos_nao_registrados int := 0;
  v_fotos_com_hash int := 0;
  v_cotas_pagas int := 0;
  v_total_pago_ct bigint := 0;
  v_resultado_json jsonb := 'null'::jsonb;
  v_sena bigint := 0;
  v_quina bigint := 0;
  v_quadra bigint := 0;
  v_jogos_json jsonb := '[]'::jsonb;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador', 'participante']);

  select b.* into v_bolao from public.bolao b where b.id = p_bolao_id;
  select c.* into v_concurso from public.concurso c where c.id = v_bolao.concurso_id;
  v_nao_declarado := (v_bolao.registro_nao_declarado_em is not null);

  select l.* into v_lista
    from public.lista_jogos l
   where l.bolao_id = p_bolao_id
     and l.selada_em is not null
   limit 1;

  if v_lista.id is not null then
    select pg_catalog.count(*) filter (where rv.status in ('registrado', 'corrigido'))::int,
           pg_catalog.count(*) filter (where rv.status = 'nao_registrado')::int
      into v_jogos_registrados, v_jogos_nao_registrados
      from public.jogo j
      left join interno.registro_vigente rv on rv.jogo_id = j.id
     where j.lista_id = v_lista.id;

    select f.* into v_fech
      from public.fechamento f
     where f.id = v_lista.fechamento_id;

    if v_fech.id is not null then
      select pg_catalog.count(*)::int
        into v_cotas_pagas
        from public.cota_elegivel ce
       where ce.fechamento_id = v_fech.id;
      v_total_pago_ct := coalesce(v_fech.total_pago_ct, 0);
    end if;
  end if;

  select pg_catalog.count(*)::int
    into v_fotos_com_hash
    from public.bilhete bi
   where bi.bolao_id = p_bolao_id;

  -- Resultado mostrado: oficial vigente; sem ele, o último provisório.
  -- divergente, substituido e retificado nunca aparecem.
  select r.* into v_res
    from public.resultado r
   where r.concurso_id = v_bolao.concurso_id
     and r.estado in ('oficial', 'provisorio')
   order by case when r.estado = 'oficial' then 0 else 1 end,
            r.versao desc
   limit 1;
  v_tem_resultado := found;

  -- A versão mostrada já foi aplicada a este bolão no estado em que está (provisória ou oficial)?
  -- Sem isso, G02 diria "Não foi dessa vez" com o resumo zerado entre a confirmação e a conferência.
  if v_tem_resultado then
    v_conferido := exists (
      select 1
        from public.resultado_aplicacao a
       where a.bolao_id = p_bolao_id
         and a.resultado_id = v_res.id
         and a.estado = v_res.estado
    );
  end if;

  if v_tem_resultado then
    v_resultado_json := pg_catalog.jsonb_build_object(
      'versao', v_res.versao,
      'estado', v_res.estado,
      'origem', v_res.origem,
      'dezenas', pg_catalog.to_jsonb(v_res.dezenas),
      'oficial_em', case
        when v_res.estado = 'oficial' and v_res.confirmado_em is not null
          then interno.instante_utc(v_res.confirmado_em)
        else null
      end,
      'faixas', v_res.faixas
    );

    if not v_nao_declarado then
      select coalesce(pg_catalog.sum((cj.contagens ->> 'sena')::bigint) filter (where cj.vale_para_premio), 0),
             coalesce(pg_catalog.sum((cj.contagens ->> 'quina')::bigint) filter (where cj.vale_para_premio), 0),
             coalesce(pg_catalog.sum((cj.contagens ->> 'quadra')::bigint) filter (where cj.vale_para_premio), 0)
        into v_sena, v_quina, v_quadra
        from public.conferencia_jogo cj
       where cj.bolao_id = p_bolao_id
         and cj.resultado_id = v_res.id;

      select coalesce(
        pg_catalog.jsonb_agg(
          pg_catalog.jsonb_build_object(
            'ordem', x.ordem,
            'dezenas', pg_catalog.to_jsonb(x.dezenas_usadas),
            'acertadas', pg_catalog.to_jsonb(x.acertadas),
            'contagens', x.contagens,
            'vale_para_premio', x.vale_para_premio,
            'teria_acertado', not x.vale_para_premio,
            'corrigido', x.corrigido
          )
          order by x.ordem
        ),
        '[]'::jsonb
      )
        into v_jogos_json
        from (
          select j.ordem,
                 cj.contagens,
                 cj.vale_para_premio,
                 (cj.vale_para_premio and rj.status = 'corrigido') as corrigido,
                 case
                   when cj.vale_para_premio and rj.dezenas_reais is not null then rj.dezenas_reais
                   else j.dezenas
                 end as dezenas_usadas,
                 array(
                   select d
                     from pg_catalog.unnest(
                       case
                         when cj.vale_para_premio and rj.dezenas_reais is not null then rj.dezenas_reais
                         else j.dezenas
                       end
                     ) d
                    where d = any(v_res.dezenas)
                    order by d
                 ) as acertadas
            from public.conferencia_jogo cj
            join public.jogo j on j.id = cj.jogo_id
            left join public.registro_jogo rj
              on rj.jogo_id = cj.jogo_id
             and rj.versao = cj.registro_versao
           where cj.bolao_id = p_bolao_id
             and cj.resultado_id = v_res.id
             and (
               coalesce((cj.contagens ->> 'sena')::bigint, 0)
               + coalesce((cj.contagens ->> 'quina')::bigint, 0)
               + coalesce((cj.contagens ->> 'quadra')::bigint, 0)
             ) > 0
        ) x;
    end if;
  end if;

  return pg_catalog.jsonb_build_object(
    'estado_bolao', v_bolao.estado,
    'registro_nao_declarado', v_nao_declarado,
    'contagem', pg_catalog.jsonb_build_object(
      'sorteio_previsto_em', interno.instante_utc(v_concurso.sorteio_previsto_em),
      'jogos_registrados', v_jogos_registrados,
      'jogos_nao_registrados', v_jogos_nao_registrados,
      'codigo_publico', v_lista.codigo_publico,
      'fotos_com_hash', v_fotos_com_hash,
      'cotas_pagas', v_cotas_pagas,
      'total_pago_ct', v_total_pago_ct
    ),
    'resultado', v_resultado_json,
    'conferido', v_conferido,
    'premiado', (v_sena + v_quina + v_quadra) > 0,
    'resumo', pg_catalog.jsonb_build_object(
      'sena', v_sena,
      'quina', v_quina,
      'quadra', v_quadra
    ),
    'jogos', v_jogos_json
  );
end;
$$;

comment on function public.ler_resultado_bolao(uuid) is 'rpc:autenticado';
