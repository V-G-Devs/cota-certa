-- F08.10: leituras public.ler_fechamento e public.ler_lista_selada por papel.
-- Seleção explícita de colunas; participante nunca recebe nomes de inadimplentes nem chaves de
-- conciliação/verificação (LGPD D-14.3).

create function public.ler_fechamento(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_fech public.fechamento;
  v_cfg public.config_loteria;
  v_ultima public.lista_jogos;
  v_tem_fech boolean := false;
  v_tem_lista boolean := false;
  v_qtd_jogos int := 0;
  v_fase text;
  v_cotas_pagas int := 0;
  v_total_pago_ct bigint := 0;
  v_cotas_fora int := 0;
  v_publicado_em timestamptz;
  v_previa jsonb := '[]'::jsonb;
  v_lista_json jsonb := null;
  v_res jsonb;
  v_verificacoes jsonb;
  v_pendentes_conf int;
  v_devolucoes_pend int;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador', 'participante']);

  select x.* into b from public.bolao x where x.id = p_bolao_id;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;

  v_cfg := public.config_vigente(p_bolao_id);

  select f.* into v_fech from public.fechamento f where f.bolao_id = p_bolao_id;
  v_tem_fech := found;

  select l.* into v_ultima
    from public.lista_jogos l
   where l.bolao_id = p_bolao_id
   order by (l.selada_em is not null) desc, l.versao desc
   limit 1;
  v_tem_lista := found;

  if v_tem_lista then
    select pg_catalog.count(*)::int into v_qtd_jogos
      from public.jogo j
     where j.lista_id = v_ultima.id;

    select coalesce(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object('ordem', sub.ordem, 'dezenas', pg_catalog.to_jsonb(sub.dezenas))
        order by sub.ordem asc
      ),
      '[]'::jsonb
    )
      into v_previa
      from (
        select j.ordem, j.dezenas
          from public.jogo j
         where j.lista_id = v_ultima.id
         order by j.ordem asc
         limit 3
      ) sub;

    v_lista_json := pg_catalog.jsonb_build_object(
      'id', v_ultima.id,
      'versao', v_ultima.versao,
      'base', v_ultima.base,
      'jogos', v_qtd_jogos,
      'custo_ct', v_ultima.custo_ct,
      'sobra_ct', v_ultima.sobra_ct,
      'dezenas_sugeridas_usadas', coalesce((v_ultima.resumo ->> 'dezenas_sugeridas_usadas')::int, 0),
      'previa', v_previa
    );
  end if;

  if b.estado = 'cancelado' then
    v_fase := 'cancelado';
  elsif b.estado in ('montado', 'registrado', 'sorteado', 'rateado', 'encerrado')
        or (v_tem_lista and v_ultima.selada_em is not null) then
    v_fase := 'selado';
  elsif b.estado in ('rascunho', 'aberto') then
    v_fase := 'aberto';
  elsif b.estado = 'fechado' and (not v_tem_fech or v_fech.finalizado_em is null) then
    v_fase := 'conciliando';
  elsif b.estado = 'fechado' and v_tem_fech and v_fech.finalizado_em is not null then
    if coalesce(v_fech.orcamento_ct, 0) < v_cfg.preco_base_ct
       or (v_tem_lista and v_ultima.base = 'final' and v_qtd_jogos = 0) then
      v_fase := 'sem_jogos';
    else
      v_fase := 'revisao';
    end if;
  else
    v_fase := 'aberto';
  end if;

  if v_tem_fech and v_fech.finalizado_em is not null then
    select pg_catalog.count(*)::int, coalesce(pg_catalog.sum(ce.valor_ct), 0)::bigint
      into v_cotas_pagas, v_total_pago_ct
      from public.cota_elegivel ce
     where ce.fechamento_id = v_fech.id;

    select coalesce((e.dados_publicaveis ->> 'cotas_fora')::int, 0)
      into v_cotas_fora
      from public.evento_auditoria e
     where e.bolao_id = p_bolao_id and e.tipo = 'conciliacao_encerrada'
     order by e.seq desc
     limit 1;
    v_cotas_fora := coalesce(v_cotas_fora, 0);
  else
    select pg_catalog.count(*)::int, coalesce(pg_catalog.sum(ba.valor_ct), 0)::bigint
      into v_cotas_pagas, v_total_pago_ct
      from interno.base_atual(p_bolao_id) ba;

    select pg_catalog.count(*)::int into v_cotas_fora
      from public.cota c
     where c.bolao_id = p_bolao_id
       and c.estado in ('reservada', 'aguardando_pagamento');
  end if;

  select pg_catalog.min(cv.publicado_em) into v_publicado_em
    from public.combinado_versao cv
   where cv.bolao_id = p_bolao_id;

  v_res := pg_catalog.jsonb_build_object(
    'estado', b.estado,
    'fase', v_fase,
    'fecha_em', b.fecha_em,
    'conciliacao_ate', b.conciliacao_ate,
    'selo_limite_em', b.selo_limite_em,
    'agora_servidor', interno.agora(),
    'compromisso_semente_hex', case when b.compromisso_semente is null then null else pg_catalog.encode(b.compromisso_semente, 'hex') end,
    'publicado_em', v_publicado_em,
    'formato', b.formato,
    'cotas_pagas', v_cotas_pagas,
    'total_pago_ct', v_total_pago_ct,
    'cotas_fora', v_cotas_fora,
    'lista', v_lista_json
  );

  -- Somente o organizador recebe pendências de verificação, confirmação e devoluções (D-14.3, D-13.27).
  if interno.tem_papel(p_bolao_id, array['organizador']) then
    select coalesce(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'pagamento_id', p.id,
          'reserva_id', p.reserva_id,
          'nome_curto', pa.nome_curto,
          'valor_ct', coalesce(p.valor_recebido_ct, p.valor_esperado_ct),
          'chave_antiga_mascara', case when k.vigente_ate is not null then k.mascara else null end,
          'estado', p.estado
        )
        order by p.informado_em asc nulls last, p.criado_em asc, p.id asc
      ),
      '[]'::jsonb
    )
      into v_verificacoes
      from public.pagamento p
      join public.reserva r on r.id = p.reserva_id
      join public.participante pa on pa.id = r.participante_id
      left join public.chave_pix_historico k on k.id = p.recebedor_versao_id
     where p.bolao_id = p_bolao_id
       and p.estado = 'verificacao_pendente';

    select pg_catalog.count(*)::int into v_pendentes_conf
      from public.pagamento p
     where p.bolao_id = p_bolao_id
       and p.estado in ('informado', 'divergente');

    select pg_catalog.count(*)::int into v_devolucoes_pend
      from public.ajuste_cota a
     where a.bolao_id = p_bolao_id
       and a.tipo <> 'transferencia'
       and a.estado in ('pendente', 'parcial');

    v_res := v_res || pg_catalog.jsonb_build_object(
      'verificacoes_pendentes', v_verificacoes,
      'pendentes_confirmacao', v_pendentes_conf,
      'devolucoes_pendentes', v_devolucoes_pend
    );
  end if;

  return v_res;
end;
$$;

comment on function public.ler_fechamento(uuid) is 'rpc:autenticado';

create function public.ler_lista_selada(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_lista public.lista_jogos;
  v_jogos jsonb;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador', 'participante']);

  select x.* into b from public.bolao x where x.id = p_bolao_id;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;

  select l.* into v_lista
    from public.lista_jogos l
   where l.bolao_id = p_bolao_id
     and l.selada_em is not null
   limit 1;

  if not found then
    perform interno.falhar('lista_nao_selada');
  end if;

  select coalesce(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'ordem', j.ordem,
        'dezenas', pg_catalog.to_jsonb(j.dezenas),
        'custo_ct', j.custo_ct,
        'origem', j.origem
      )
      order by j.ordem asc
    ),
    '[]'::jsonb
  )
    into v_jogos
    from public.jogo j
   where j.lista_id = v_lista.id;

  return pg_catalog.jsonb_build_object(
    'lista_id', v_lista.id,
    'nome_bolao', b.nome,
    'codigo_publico', v_lista.codigo_publico,
    'hash', pg_catalog.encode(v_lista.hash, 'hex'),
    'selada_em', interno.instante_utc(v_lista.selada_em),
    'origem', v_lista.origem_selo,
    'semente_hex', pg_catalog.encode(v_lista.semente_revelada, 'hex'),
    'jogos', v_jogos,
    'custo_ct', v_lista.custo_ct,
    'sobra_ct', v_lista.sobra_ct
  );
end;
$$;

comment on function public.ler_lista_selada(uuid) is 'rpc:autenticado';

revoke execute on function
  public.ler_fechamento(uuid),
  public.ler_lista_selada(uuid)
  from public, anon, authenticated;

grant execute on function
  public.ler_fechamento(uuid),
  public.ler_lista_selada(uuid)
  to authenticated;
