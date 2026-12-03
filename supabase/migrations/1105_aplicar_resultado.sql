-- F11.6: ler_entrada_conferencia e aplicar_resultado (validação combinatória §8.3 no banco,
-- gravação idempotente em conferencia_jogo, transição registrado -> sorteado só no oficial,
-- eventos de auditoria, avisos via interno.enfileirar_aviso_membros e Broadcast privado).
-- Reutiliza interno.combinacoes(int, int) criado na F08 (0804_montagem_candidata.sql).
-- O modelo resultado_corrigido é semeado em 1493_modelo_aviso_f11_corrigido.sql (após 1401).

create function interno.ler_entrada_conferencia(
  p_bolao_id uuid,
  p_resultado_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_bolao public.bolao;
  v_res public.resultado;
  v_lista public.lista_jogos;
  v_jogos jsonb;
begin
  select b.* into v_bolao from public.bolao b where b.id = p_bolao_id;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;

  if v_bolao.registro_nao_declarado_em is not null then
    perform interno.falhar('registro_nao_declarado');
  end if;

  select r.* into v_res
    from public.resultado r
   where r.id = p_resultado_id
     and r.concurso_id = v_bolao.concurso_id;
  if not found then
    perform interno.falhar('resultado_inexistente');
  end if;

  select l.* into v_lista
    from public.lista_jogos l
   where l.bolao_id = p_bolao_id
     and l.selada_em is not null;
  if not found then
    perform interno.falhar('lista_nao_selada');
  end if;

  select coalesce(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'jogo_id', j.id,
        'ordem', j.ordem,
        'dezenas', pg_catalog.to_jsonb(j.dezenas),
        'registrado', coalesce(rv.status in ('registrado', 'corrigido'), false),
        'dezenas_reais', case
          when rv.status = 'corrigido' then pg_catalog.to_jsonb(rj.dezenas_reais)
          else null
        end,
        'registro_versao', case
          when rv.status in ('registrado', 'corrigido') then rv.versao
          else null
        end
      )
      order by j.ordem
    ),
    '[]'::jsonb
  )
    into v_jogos
    from public.jogo j
    left join interno.registro_vigente rv on rv.jogo_id = j.id
    left join public.registro_jogo rj on rj.jogo_id = j.id and rj.versao = rv.versao
   where j.lista_id = v_lista.id;

  return pg_catalog.jsonb_build_object(
    'bolao_id', p_bolao_id,
    'resultado_id', p_resultado_id,
    'sorteadas', pg_catalog.to_jsonb(v_res.dezenas),
    'jogos', v_jogos
  );
end;
$$;

create function interno.resumo_faixas_texto(
  p_sena bigint,
  p_quina bigint,
  p_quadra bigint,
  p_jogos int
)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_partes text[] := '{}'::text[];
begin
  if p_sena > 0 then
    v_partes := pg_catalog.array_append(
      v_partes,
      p_sena::text || case when p_sena = 1 then ' sena' else ' senas' end
    );
  end if;
  if p_quina > 0 then
    v_partes := pg_catalog.array_append(
      v_partes,
      p_quina::text || case when p_quina = 1 then ' quina' else ' quinas' end
    );
  end if;
  if p_quadra > 0 then
    v_partes := pg_catalog.array_append(
      v_partes,
      p_quadra::text || case when p_quadra = 1 then ' quadra' else ' quadras' end
    );
  end if;

  if pg_catalog.cardinality(v_partes) > 0 then
    return 'O bolão foi premiado! ' || pg_catalog.array_to_string(v_partes, ' · ');
  end if;

  return 'Não foi dessa vez — ' || p_jogos::text || case when p_jogos = 1 then ' jogo conferido' else ' jogos conferidos' end;
end;
$$;

create function interno.aplicar_resultado(
  p_bolao_id uuid,
  p_resultado_id uuid,
  p_conferencia jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_res public.resultado;
  v_lista public.lista_jogos;
  v_qtd_jogos int;
  v_qtd_entrada int;
  v_jogo record;
  v_item jsonb;
  v_itens_match int;
  v_registrado boolean;
  v_dezenas_usadas smallint[];
  v_n int;
  v_k int;
  v_sena bigint;
  v_quina bigint;
  v_quadra bigint;
  v_total_sena bigint := 0;
  v_total_quina bigint := 0;
  v_total_quadra bigint := 0;
  v_ja_aplicado boolean;
  v_premiado boolean;
  v_resumo jsonb;
  v_resumo_txt text;
  v_estado_bolao text;
  v_conf_total int;
  v_conf_vinculo int;
  v_dezenas_ant smallint[];
  v_dezenas_mudaram boolean := false;
begin
  b := public.travar_bolao(p_bolao_id);

  if b.registro_nao_declarado_em is not null then
    perform interno.falhar('registro_nao_declarado');
  end if;

  if b.estado not in ('registrado', 'sorteado', 'rateado', 'encerrado') then
    perform interno.falhar('estado_invalido');
  end if;

  select r.* into v_res
    from public.resultado r
   where r.id = p_resultado_id
     and r.concurso_id = b.concurso_id;
  if not found then
    perform interno.falhar('resultado_inexistente');
  end if;

  if v_res.estado not in ('provisorio', 'oficial') then
    perform interno.falhar('versao_desatualizada');
  end if;

  select l.* into v_lista
    from public.lista_jogos l
   where l.bolao_id = p_bolao_id
     and l.selada_em is not null;
  if not found then
    perform interno.falhar('lista_nao_selada');
  end if;

  if p_conferencia is null or pg_catalog.jsonb_typeof(p_conferencia) <> 'array' then
    perform interno.falhar('conferencia_inconsistente');
  end if;

  select pg_catalog.count(*)::int
    into v_qtd_jogos
    from public.jogo j
   where j.lista_id = v_lista.id;

  v_qtd_entrada := pg_catalog.jsonb_array_length(p_conferencia);
  if v_qtd_entrada <> v_qtd_jogos then
    perform interno.falhar('conferencia_inconsistente');
  end if;

  -- Verifica se esta versão já foi aplicada anteriormente (idempotência).
  v_ja_aplicado := exists (
    select 1
      from public.conferencia_jogo cj
     where cj.bolao_id = p_bolao_id
       and cj.resultado_id = p_resultado_id
  );

  -- Valida cada jogo selado contra a conferência enviada e grava em conferencia_jogo.
  for v_jogo in
    select j.id as jogo_id,
           j.ordem,
           j.dezenas,
           rv.versao as rv_versao,
           rv.status as rv_status,
           rj.dezenas_reais
      from public.jogo j
      left join interno.registro_vigente rv on rv.jogo_id = j.id
      left join public.registro_jogo rj on rj.jogo_id = j.id and rj.versao = rv.versao
     where j.lista_id = v_lista.id
     order by j.ordem
  loop
    select pg_catalog.count(*)::int, (pg_catalog.array_agg(elem))[1]
      into v_itens_match, v_item
      from pg_catalog.jsonb_array_elements(p_conferencia) elem
     where elem ->> 'jogo_id' = v_jogo.jogo_id::text;

    if v_itens_match <> 1 or v_item is null or pg_catalog.jsonb_typeof(v_item -> 'contagens') <> 'object' then
      perform interno.falhar('conferencia_inconsistente');
    end if;

    v_registrado := coalesce(v_jogo.rv_status in ('registrado', 'corrigido'), false);
    v_dezenas_usadas := case
      when v_registrado then coalesce(v_jogo.dezenas_reais, v_jogo.dezenas)
      else v_jogo.dezenas
    end;

    v_n := pg_catalog.cardinality(v_dezenas_usadas);
    select pg_catalog.cardinality(
      array(
        select pg_catalog.unnest(v_dezenas_usadas)
        intersect
        select pg_catalog.unnest(v_res.dezenas)
      )
    ) into v_k;

    v_sena := interno.combinacoes(v_k, 6) * interno.combinacoes(v_n - v_k, 0);
    v_quina := interno.combinacoes(v_k, 5) * interno.combinacoes(v_n - v_k, 1);
    v_quadra := interno.combinacoes(v_k, 4) * interno.combinacoes(v_n - v_k, 2);

    if (v_item ->> 'acertos') is null
       or (v_item ->> 'vale_para_premio') is null
       or (v_item -> 'contagens' ->> 'sena') is null
       or (v_item -> 'contagens' ->> 'quina') is null
       or (v_item -> 'contagens' ->> 'quadra') is null
       or (v_item ->> 'acertos')::int <> v_k
       or (v_item ->> 'vale_para_premio')::boolean <> v_registrado
       or (v_item -> 'contagens' ->> 'sena')::bigint <> v_sena
       or (v_item -> 'contagens' ->> 'quina')::bigint <> v_quina
       or (v_item -> 'contagens' ->> 'quadra')::bigint <> v_quadra then
      perform interno.falhar('conferencia_inconsistente');
    end if;

    if v_registrado then
      v_total_sena := v_total_sena + v_sena;
      v_total_quina := v_total_quina + v_quina;
      v_total_quadra := v_total_quadra + v_quadra;
    end if;

    insert into public.conferencia_jogo (
      resultado_id, bolao_id, jogo_id, registro_versao, acertos, contagens, vale_para_premio
    )
    values (
      p_resultado_id,
      p_bolao_id,
      v_jogo.jogo_id,
      case when v_registrado then v_jogo.rv_versao else null end,
      v_k::smallint,
      pg_catalog.jsonb_build_object('sena', v_sena, 'quina', v_quina, 'quadra', v_quadra),
      v_registrado
    )
    on conflict (resultado_id, jogo_id) do nothing;
  end loop;

  v_premiado := (v_total_sena + v_total_quina + v_total_quadra) > 0;
  v_resumo := pg_catalog.jsonb_build_object(
    'sena', v_total_sena,
    'quina', v_total_quina,
    'quadra', v_total_quadra
  );
  v_estado_bolao := b.estado;

  if v_ja_aplicado then
    return pg_catalog.jsonb_build_object(
      'estado_bolao', v_estado_bolao,
      'premiado', v_premiado,
      'resumo', v_resumo
    );
  end if;

  v_resumo_txt := interno.resumo_faixas_texto(v_total_sena, v_total_quina, v_total_quadra, v_qtd_jogos);

  if v_res.estado = 'provisorio' then
    perform public.registrar_evento(
      p_bolao_id,
      'resultado_provisorio',
      null,
      pg_catalog.jsonb_build_object(
        'versao', v_res.versao,
        'origem', v_res.origem,
        'resumo', v_resumo
      )
    );

    perform realtime.send(
      pg_catalog.jsonb_build_object('estado', 'provisorio', 'versao', v_res.versao),
      'resultado',
      'bolao:' || p_bolao_id::text,
      true
    );
  elsif v_res.estado = 'oficial' and b.estado = 'registrado' then
    select pg_catalog.count(*)::int,
           pg_catalog.count(*) filter (where coalesce((rc.vinculo ->> 'tem_vinculo')::boolean, false))::int
      into v_conf_total, v_conf_vinculo
      from public.resultado_confirmacao rc
     where rc.resultado_id = p_resultado_id;

    update public.bolao set estado = 'sorteado' where id = p_bolao_id;
    v_estado_bolao := 'sorteado';

    -- Eventos sem identificar operador (D-14.7).
    perform public.registrar_evento(
      p_bolao_id,
      'resultado_oficial',
      null,
      pg_catalog.jsonb_build_object(
        'versao', v_res.versao,
        'origem', v_res.origem,
        'conteudo_hash', pg_catalog.encode(v_res.conteudo_hash, 'hex'),
        'confirmacoes', v_conf_total,
        'confirmacoes_com_vinculo', v_conf_vinculo
      )
    );

    perform public.registrar_evento(
      p_bolao_id,
      'resultado_aplicado',
      null,
      pg_catalog.jsonb_build_object(
        'versao', v_res.versao,
        'premiado', v_premiado,
        'resumo', v_resumo
      )
    );

    perform interno.enfileirar_aviso_membros(
      p_bolao_id,
      'resultado_conferido',
      'resultado:' || p_resultado_id::text || ':bolao:' || p_bolao_id::text,
      pg_catalog.jsonb_build_object('resumo', v_resumo_txt),
      array['participante', 'organizador', 'coorganizador']
    );

    perform realtime.send(
      pg_catalog.jsonb_build_object('estado', 'oficial', 'versao', v_res.versao),
      'resultado',
      'bolao:' || p_bolao_id::text,
      true
    );
  elsif v_res.estado = 'oficial' and b.estado in ('sorteado', 'rateado', 'encerrado') then
    select r_ant.dezenas
      into v_dezenas_ant
      from public.resultado r_ant
     where r_ant.concurso_id = v_res.concurso_id
       and r_ant.id <> v_res.id
       and r_ant.estado = 'retificado'
     order by r_ant.versao desc
     limit 1;

    v_dezenas_mudaram := (v_dezenas_ant is not null and v_dezenas_ant is distinct from v_res.dezenas);

    perform public.registrar_evento(
      p_bolao_id,
      'resultado_corrigido',
      null,
      pg_catalog.jsonb_build_object(
        'versao', v_res.versao,
        'dezenas_mudaram', v_dezenas_mudaram,
        'resumo', v_resumo
      )
    );

    if b.estado = 'sorteado' then
      perform interno.enfileirar_aviso_membros(
        p_bolao_id,
        'resultado_corrigido',
        'resultado:' || p_resultado_id::text || ':bolao:' || p_bolao_id::text || ':corrigido',
        pg_catalog.jsonb_build_object('resumo', v_resumo_txt),
        array['participante', 'organizador', 'coorganizador']
      );
    elsif v_dezenas_mudaram then
      perform interno.alertar_equipe_resultado(
        v_res.concurso_id,
        'retificacao_apos_rateio',
        p_bolao_id
      );
    end if;

    perform realtime.send(
      pg_catalog.jsonb_build_object('estado', 'oficial', 'versao', v_res.versao, 'corrigido', true),
      'resultado',
      'bolao:' || p_bolao_id::text,
      true
    );
  end if;

  return pg_catalog.jsonb_build_object(
    'estado_bolao', v_estado_bolao,
    'premiado', v_premiado,
    'resumo', v_resumo
  );
end;
$$;

revoke execute on function
  interno.ler_entrada_conferencia(uuid, uuid),
  interno.resumo_faixas_texto(bigint, bigint, bigint, int),
  interno.aplicar_resultado(uuid, uuid, jsonb)
  from public, anon, authenticated;

grant execute on function
  interno.ler_entrada_conferencia(uuid, uuid),
  interno.resumo_faixas_texto(bigint, bigint, bigint, int),
  interno.aplicar_resultado(uuid, uuid, jsonb)
  to service_role;
