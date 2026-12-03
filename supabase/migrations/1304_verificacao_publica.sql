-- O quociente do prêmio pela soma dos pesos fica privado. O resto e as parcelas
-- reduzidas pelo quociente permitem refazer o arredondamento sem publicar valores.
create function interno.rateio_publico_normalizado(p_bolao_id uuid)
returns jsonb
language sql stable
set search_path = ''
as $$
  with parcelas as (
    select r.recebido_ct, pc.valor_ct, pc.cota_numero, pc.ordem_resto, ce.peso,
           pg_catalog.sum(ce.peso) over () as peso_total
    from public.rateio r
    join public.premio_cota pc on pc.rateio_id = r.id
    join public.cota_elegivel ce on ce.fechamento_id = r.fechamento_id and ce.cota_id = pc.cota_id
    where r.bolao_id = p_bolao_id and r.estado = 'confirmado'
  )
  select pg_catalog.jsonb_build_object(
    'resto', recebido_ct % peso_total,
    'parcelas', pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'peso', peso, 'ordem_resto', ordem_resto,
      'parcela_normalizada', valor_ct - (recebido_ct / peso_total) * peso
    ) order by cota_numero)
  )
  from parcelas
  where recebido_ct >= peso_total
  group by recebido_ct, peso_total;
$$;

create function interno.dados_verificacao(p_bolao_id uuid, p_cota jsonb)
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
    'rateio', interno.rateio_publico_normalizado(b.id)
  )
  from public.bolao b join public.concurso c on c.id = b.concurso_id
  left join public.fechamento f on f.bolao_id = b.id
  left join public.lista_jogos l on l.bolao_id = b.id and l.selada_em is not null
  where b.id = p_bolao_id;
$$;

create function interno.verificacao_por_token(p_token_hash bytea)
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v record;
  v_situacao text;
begin
  select c.id, c.bolao_id, c.numero, c.estado, c.reserva_id as atribuicao,
    vc.reserva_id as token_reserva, vc.revogado_em, b.estado as estado_bolao, b.total_cotas,
    f.id as fechamento_id, f.finalizado_em, r.estado as estado_reserva,
    exists (select 1 from public.cota_elegivel ce where ce.fechamento_id = f.id and ce.cota_id = c.id) as elegivel
  into v
  from public.verificacao_cota vc
  join public.cota c on c.id = vc.cota_id
  join public.bolao b on b.id = c.bolao_id
  join public.reserva r on r.id = vc.reserva_id and r.bolao_id = b.id
  left join public.fechamento f on f.bolao_id = b.id
  where vc.token_hash = p_token_hash;
  if not found then return null; end if;

  if v.estado_bolao <> 'cancelado' and v.finalizado_em is not null and not v.elegivel
      and v.estado_reserva = 'expirada' and exists (
        select 1 from public.evento_auditoria e where e.bolao_id = v.bolao_id
          and e.tipo = 'reserva_expirada_no_fechamento'
          and e.dados_publicaveis->>'reserva_id' = v.token_reserva::text
          and (v.revogado_em is null or e.ocorrido_em = pg_catalog.date_trunc('second', v.revogado_em))
      ) then
    v_situacao := 'ficou_de_fora';
  elsif v.revogado_em is not null or v.estado = 'livre' or v.estado_bolao in ('rascunho', 'cancelado')
      or v.atribuicao is distinct from v.token_reserva or v.estado_reserva in ('desistente', 'expirada') then
    return '{"cota":{"situacao":"inativa"}}'::jsonb;
  elsif v.estado = 'paga' and (v.elegivel or v.finalizado_em is null) then
    v_situacao := 'paga_incluida';
  elsif v.finalizado_em is not null then
    v_situacao := 'ficou_de_fora';
  else
    v_situacao := 'reservada_nao_paga';
  end if;
  return interno.dados_verificacao(v.bolao_id, pg_catalog.jsonb_build_object(
    'numero', v.numero, 'total_cotas', v.total_cotas, 'situacao', v_situacao
  ));
end;
$$;

create function interno.verificacao_por_selo(p_codigo_publico text, p_hash_hex text default null)
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v_opcoes jsonb;
  v_bolao uuid;
  v_hash bytea;
begin
  if p_codigo_publico is null or p_codigo_publico !~ '^[0-9A-F]{4}-[0-9A-F]{4}$' then return null; end if;
  if p_hash_hex is not null then
    if p_hash_hex !~* '^[a-f0-9]{64}$' then return null; end if;
    v_hash := pg_catalog.decode(p_hash_hex, 'hex');
  end if;
  select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'hash_hex', pg_catalog.encode(l.hash, 'hex'), 'concurso', c.numero, 'selada_em', l.selada_em
  ) order by l.selada_em desc, l.hash), (pg_catalog.array_agg(l.bolao_id))[1]
  into v_opcoes, v_bolao
  from public.lista_jogos l join public.bolao b on b.id = l.bolao_id
  join public.concurso c on c.id = b.concurso_id
  where l.selada_em is not null and l.hash is not null and l.codigo_publico = p_codigo_publico
    and (v_hash is null or l.hash = v_hash);
  if v_bolao is null then return null; end if;
  if pg_catalog.jsonb_array_length(v_opcoes) > 1 then
    return pg_catalog.jsonb_build_object('ambiguo', true, 'opcoes', v_opcoes);
  end if;
  return interno.dados_verificacao(v_bolao, null);
end;
$$;

create index lista_jogos_codigo_publico_idx on public.lista_jogos (codigo_publico, hash)
  where selada_em is not null;

revoke execute on function interno.dados_verificacao(uuid, jsonb), interno.rateio_publico_normalizado(uuid),
  interno.verificacao_por_token(bytea), interno.verificacao_por_selo(text, text)
  from public, anon, authenticated, service_role;
grant execute on function interno.verificacao_por_token(bytea), interno.verificacao_por_selo(text, text)
  to service_role;
