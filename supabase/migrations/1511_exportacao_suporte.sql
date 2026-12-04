-- O protocolo aberto pelo suporte vincula a autorização temporária a um único titular.
create function interno.autorizar_exportacao_titular(p_perfil_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_operador uuid := public.operador_sql('privacidade');
  v_ocorrencia public.ocorrencia;
begin
  if not exists (select 1 from public.perfil p where p.id = p_perfil_id and p.status <> 'excluido') then
    perform interno.falhar('perfil_inexistente');
  end if;
  loop
    insert into public.ocorrencia (protocolo, autor_id, origem, tipo)
    values (public.gerar_protocolo(), p_perfil_id, 'suporte', 'privacidade_exportacao')
    on conflict on constraint ocorrencia_protocolo_key do nothing returning * into v_ocorrencia;
    exit when found;
  end loop;
  perform interno.registrar_auditoria_equipe(v_operador, 'privacidade', 'exportacao_autorizada',
    'ocorrencia', v_ocorrencia.id, null, 'ok');
  return v_ocorrencia.protocolo;
end;
$$;

create function interno.exportar_dados_titular(p_protocolo text, p_perfil_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_operador uuid := public.operador_sql('privacidade');
  v_ocorrencia_id uuid;
  v_agora timestamptz := pg_catalog.now();
  v_resultado jsonb;
begin
  select o.id into v_ocorrencia_id from public.ocorrencia o
   where o.protocolo = p_protocolo and o.autor_id = p_perfil_id
     and o.origem = 'suporte' and o.tipo = 'privacidade_exportacao'
     and o.estado not in ('encerrada', 'arquivada')
     and o.criada_em <= v_agora and v_agora < o.criada_em + interval '15 days'
   for share;
  if not found then
    perform interno.falhar('protocolo_inexistente');
  end if;

  with vinculos as (
    select bp.bolao_id, bp.papel from public.bolao_papel bp where bp.perfil_id = p_perfil_id
    union
    select p.bolao_id, 'participante' from public.participante p where p.perfil_id = p_perfil_id
  ),
  boloes as (
    select b.id, b.nome, b.organizador_id,
           pg_catalog.array_agg(v.papel order by case v.papel when 'organizador' then 1 when 'coorganizador' then 2 else 3 end) as papeis
      from vinculos v join public.bolao b on b.id = v.bolao_id group by b.id
  )
  select pg_catalog.jsonb_build_object(
    'gerado_em', v_agora,
    'perfil', pg_catalog.jsonb_build_object('nome', pf.nome, 'nome_curto', pf.nome_curto, 'verificado_em', pf.verificado_em),
    'aceites', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('tipo', d.tipo, 'versao', d.versao,
        'declarou_18', a.declarou_18, 'aceito_em', a.aceito_em, 'origem', a.origem) order by a.aceito_em, d.tipo)
        from public.aceite_conta a join public.documento_legal d on d.id = a.documento_id
       where a.perfil_id = p_perfil_id
    ), '[]'::jsonb),
    'boloes', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'bolao_id', b.id, 'nome', b.nome, 'papel', b.papeis[1], 'papeis', b.papeis,
        'pix_premio_mascara', priv.pix_premio_mascara,
        'pix_organizador_mascara', (
          select h.mascara from public.chave_pix_historico h
           where h.bolao_id = b.id and b.organizador_id = p_perfil_id
           order by h.versao desc limit 1
        ),
        'cotas', coalesce((
          select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
            'numero', c.numero, 'estado', c.estado, 'valor_ct', c.valor_ct) order by c.numero)
            from public.cota c where c.bolao_id = b.id and c.titular_id = pa.id
        ), '[]'::jsonb),
        'pagamentos', coalesce((
          select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
            'meio', pg.meio, 'estado', pg.estado, 'valor_esperado_ct', pg.valor_esperado_ct,
            'valor_recebido_ct', pg.valor_recebido_ct, 'pago_em', pg.pago_em) order by pg.criado_em, pg.id)
            from public.pagamento pg where pg.bolao_id = b.id and pg.titular_perfil_id = p_perfil_id
        ), '[]'::jsonb),
        'ajustes', coalesce((
          select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('tipo', a.tipo, 'valor_ct', a.valor_ct,
            'estado', a.estado, 'valor_devolvido_ct', a.valor_devolvido_ct) order by a.criado_em, a.id)
            from public.ajuste_cota a where a.bolao_id = b.id
             and p_perfil_id in (a.titular_origem_perfil_id, a.titular_destino_perfil_id)
        ), '[]'::jsonb),
        'premios', coalesce((
          select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('valor_ct', pp.valor_ct,
            'estado', pp.estado, 'enviado_em', pp.enviado_em, 'recebido_em', pp.recebido_em) order by r.versao)
            from public.premio_participante pp join public.rateio r on r.id = pp.rateio_id
           where pp.participante_id = pa.id and r.bolao_id = b.id
        ), '[]'::jsonb)
      ) order by b.nome, b.id)
      from boloes b
      left join public.participante pa on pa.bolao_id = b.id and pa.perfil_id = p_perfil_id
      left join public.participante_privado priv on priv.participante_id = pa.id
    ), '[]'::jsonb),
    'protocolos', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('protocolo', q.protocolo, 'tipo', q.tipo,
        'estado', q.estado, 'criada_em', q.criada_em) order by q.criada_em, q.protocolo)
        from (
          select o.protocolo, o.tipo, o.estado, o.criada_em from public.ocorrencia o where o.autor_id = p_perfil_id
          union all
          select pp.protocolo, pp.tipo, pp.estado, pp.confirmado_em from public.pedido_privacidade pp
           where pp.perfil_id = p_perfil_id
        ) q
    ), '[]'::jsonb)
  ) into v_resultado from public.perfil pf where pf.id = p_perfil_id and pf.status <> 'excluido';
  if not found then
    perform interno.falhar('perfil_inexistente');
  end if;
  perform interno.registrar_auditoria_equipe(v_operador, 'privacidade', 'exportacao_gerada',
    'ocorrencia', v_ocorrencia_id, null, 'ok');
  return v_resultado;
end;
$$;

revoke execute on function interno.autorizar_exportacao_titular(uuid), interno.exportar_dados_titular(text, uuid)
  from public, anon, authenticated, service_role, cota_equipe;
grant execute on function interno.autorizar_exportacao_titular(uuid), interno.exportar_dados_titular(text, uuid)
  to cota_equipe;
