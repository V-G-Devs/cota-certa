-- F13 (revisão): a verificação pública também refaz a conferência no navegador. A forma pública
-- passa a trazer o resultado aplicado (o mesmo que a transparência mostra), por jogo se ele vale
-- para o prêmio e as dezenas reais quando o registro foi corrigido, e os totais por faixa que o
-- rateio usou. O resultado da loteria é público; nada aqui identifica participantes.
create or replace function interno.dados_verificacao(p_bolao_id uuid, p_cota jsonb)
returns jsonb
language sql stable
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'cota', p_cota,
    'bolao', pg_catalog.jsonb_build_object('concurso', c.numero, 'estado', b.estado,
      'cotas_pagas', (select pg_catalog.count(*) from public.cota ct where ct.bolao_id = b.id and ct.estado = 'paga'),
      'registro_nao_declarado', b.registro_nao_declarado_em is not null),
    'fotos_no_prazo', (select pg_catalog.count(*) from public.bilhete bi
      where bi.bolao_id = b.id and bi.classificacao in ('no_prazo', 'apos_limite')
        and not exists (select 1 from public.bilhete anterior
          where anterior.bolao_id = b.id and anterior.id = bi.substitui_id
            and anterior.classificacao in ('no_prazo', 'apos_limite'))),
    'lista', case when l.id is not null then pg_catalog.jsonb_build_object(
      'codigo_publico', l.codigo_publico, 'hash_hex', pg_catalog.encode(l.hash, 'hex'),
      'selada_em', l.selada_em, 'canonica', l.lista_canonica) end,
    'semente', pg_catalog.jsonb_build_object(
      'compromisso_hex', pg_catalog.encode(b.compromisso_semente, 'hex'),
      'compromisso_em', (select min(cv.publicado_em) from public.combinado_versao cv where cv.bolao_id = b.id),
      'revelada_hex', pg_catalog.encode(l.semente_revelada, 'hex')),
    'reproducao', case when l.id is not null then pg_catalog.jsonb_build_object(
      'algoritmo_versao', f.algoritmo_versao, 'bolao_id', b.id,
      'surpresinha', (select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'contexto', (select meta.item->>'contexto'
          from pg_catalog.jsonb_array_elements(
            case when pg_catalog.jsonb_typeof(l.resumo->'surpresinha') = 'array'
              then l.resumo->'surpresinha' else '[]'::jsonb end
          ) meta(item)
          where (meta.item->>'contexto') ~ ('^jogo-' || j.ordem || '-[0-9]{1,3}$') limit 1),
        'quantidade', 1, 'ordens', pg_catalog.jsonb_build_array(j.ordem)
      ) order by j.ordem), '[]'::jsonb)
        from public.jogo j where j.lista_id = l.id and j.origem = 'surpresinha')
    ) end,
    'rateio', interno.rateio_publico_normalizado(b.id),
    'conferencia', case when l.id is not null and res.id is not null then pg_catalog.jsonb_build_object(
      'estado_resultado', res.estado,
      'sorteadas', pg_catalog.to_jsonb(res.dezenas),
      'jogos', (select coalesce(pg_catalog.jsonb_agg(
          pg_catalog.jsonb_build_object('ordem', j.ordem, 'vale_para_premio', cj.vale_para_premio)
          || case when cj.registro_versao is not null and rj.dezenas_reais is not null
               then pg_catalog.jsonb_build_object('dezenas_reais', pg_catalog.to_jsonb(rj.dezenas_reais))
               else '{}'::jsonb end
          order by j.ordem), '[]'::jsonb)
        from public.conferencia_jogo cj
        join public.jogo j on j.id = cj.jogo_id
        left join public.registro_jogo rj on rj.jogo_id = j.id and rj.versao = cj.registro_versao
        where cj.bolao_id = b.id and cj.resultado_id = res.id),
      'totais', interno.contagens_premio(b.id, res.id)) end
  )
  from public.bolao b join public.concurso c on c.id = b.concurso_id
  left join public.fechamento f on f.bolao_id = b.id
  left join public.lista_jogos l on l.bolao_id = b.id and l.selada_em is not null
  left join lateral (
    select r.id, r.estado, r.dezenas
    from public.resultado_aplicacao ra join public.resultado r on r.id = ra.resultado_id
    where ra.bolao_id = b.id and ra.estado = r.estado and r.estado in ('oficial', 'provisorio')
    order by (r.estado = 'oficial') desc, r.versao desc limit 1
  ) res on true
  where b.id = p_bolao_id;
$$;
