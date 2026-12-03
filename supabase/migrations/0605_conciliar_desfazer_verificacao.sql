-- F06.5: desfazer confirmação até o fim das 2 h (L-31) e pendências de verificação (D-13.11).

create function interno.conciliar_desfazer(
  p_bolao public.bolao,
  p_item jsonb,
  p_ator uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_reserva_id uuid;
  v_reserva public.reserva;
  v_pag public.pagamento;
  v_novo_estado text;
  v_numeros int[];
begin
  begin
    v_reserva_id := (p_item ->> 'reserva_id')::uuid;
  exception when others then
    perform interno.falhar('reserva_inexistente');
  end;
  if v_reserva_id is null then
    perform interno.falhar('reserva_inexistente');
  end if;

  select r.* into v_reserva
    from public.reserva r
   where r.id = v_reserva_id and r.bolao_id = p_bolao.id;
  if not found then
    perform interno.falhar('reserva_inexistente');
  end if;

  -- Janela: aberto ou fechado com now() < conciliacao_ate (L-31).
  if not (
    p_bolao.estado = 'aberto'
    or (p_bolao.estado = 'fechado' and p_bolao.conciliacao_ate is not null and pg_catalog.now() < p_bolao.conciliacao_ate)
  ) then
    perform interno.falhar('prazo_desfazer_encerrado');
  end if;

  -- Desistência registrada: a devolução pendente é o caminho; desfazer deixaria cotas pagas sem alocação.
  if v_reserva.estado <> 'ativa' then
    perform interno.falhar('reserva_nao_ativa');
  end if;

  -- Cota já transferida (D-13.30): desfazer tiraria a cota paga do novo titular.
  if exists (
    select 1 from public.cota c
     where c.reserva_id = v_reserva_id
       and c.titular_id is distinct from v_reserva.participante_id
  ) then
    perform interno.falhar('cota_transferida');
  end if;

  select p.* into v_pag
    from public.pagamento p
   where p.reserva_id = v_reserva_id and p.estado = 'confirmado'
   order by p.confirmado_em desc nulls last, p.criado_em desc
   limit 1;
  if not found then
    perform interno.falhar('estado_pagamento_invalido');
  end if;

  v_novo_estado := case when v_pag.meio in ('dinheiro', 'autodeclarado') then 'cancelado'
                        else 'informado' end;

  update public.pagamento p
     set estado = v_novo_estado,
         confirmado_por = null,
         confirmado_em = null
   where p.id = v_pag.id;

  update public.pagamento_cota pc
     set ativo = false
   where pc.pagamento_id = v_pag.id and pc.ativo;

  if v_reserva.estado = 'ativa' then
    update public.cota c
       set estado = 'reservada'
     where c.reserva_id = v_reserva_id and c.estado = 'paga';
  end if;

  update public.ajuste_cota a
     set estado = 'cancelado'
   where a.pagamento_id = v_pag.id
     and a.tipo = 'excesso'
     and a.estado = 'pendente';

  select coalesce(pg_catalog.array_agg(c.numero order by c.numero), '{}'::int[])
    into v_numeros
    from public.cota c
   where c.reserva_id = v_reserva_id;

  perform public.registrar_evento(
    p_bolao.id, 'pagamento_desfeito', p_ator,
    pg_catalog.jsonb_build_object('cotas', pg_catalog.to_jsonb(v_numeros))
  );

  return pg_catalog.jsonb_build_object(
    'reserva_id', v_reserva_id,
    'ok', true,
    'estado', v_novo_estado
  );
end;
$$;

create function interno.conciliar_achei_pix(
  p_bolao public.bolao,
  p_item jsonb,
  p_ator uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_reserva_id uuid;
  v_reserva public.reserva;
  v_pag public.pagamento;
  v_valor bigint;
  v_ajuste_id uuid;
begin
  begin
    v_reserva_id := (p_item ->> 'reserva_id')::uuid;
  exception when others then
    perform interno.falhar('reserva_inexistente');
  end;
  if v_reserva_id is null then
    perform interno.falhar('reserva_inexistente');
  end if;

  select r.* into v_reserva
    from public.reserva r
   where r.id = v_reserva_id and r.bolao_id = p_bolao.id;
  if not found then
    perform interno.falhar('reserva_inexistente');
  end if;

  select p.* into v_pag
    from public.pagamento p
   where p.reserva_id = v_reserva_id and p.estado = 'verificacao_pendente'
   order by p.criado_em desc, p.id desc
   limit 1;
  if not found then
    perform interno.falhar('estado_pagamento_invalido');
  end if;

  if p_item ? 'valor_recebido_ct' and p_item -> 'valor_recebido_ct' is not null then
    if pg_catalog.jsonb_typeof(p_item -> 'valor_recebido_ct') <> 'number' then
      perform interno.falhar('campo_invalido');
    end if;
    v_valor := (p_item ->> 'valor_recebido_ct')::bigint;
  else
    v_valor := v_pag.valor_esperado_ct;
  end if;
  if v_valor <= 0 then
    perform interno.falhar('campo_invalido');
  end if;

  insert into public.ajuste_cota (
    bolao_id, reserva_id, pagamento_id, tipo, valor_ct, estado,
    titular_origem_id, motivo, chave_fato
  )
  values (
    p_bolao.id, v_reserva_id, v_pag.id, 'verificacao', v_valor, 'pendente',
    v_reserva.participante_id,
    coalesce(p_item ->> 'nota', 'Pix encontrado na verificação'),
    'verificacao:' || v_pag.id::text
  )
  on conflict (bolao_id, chave_fato) do nothing
  returning id into v_ajuste_id;

  -- "Achei o Pix" repetido (outro toque, outra chave de comando): o fato já está registrado.
  -- Devolve o mesmo resultado sem gravar outro evento na cadeia de auditoria.
  if v_ajuste_id is null then
    return pg_catalog.jsonb_build_object(
      'reserva_id', v_reserva_id,
      'ok', true,
      'estado', 'verificacao_pendente'
    );
  end if;

  perform public.registrar_evento(
    p_bolao.id, 'devolucao_pendente', p_ator,
    pg_catalog.jsonb_build_object(
      'pagamento_id', v_pag.id,
      'tipo', 'verificacao',
      'valor_ct', v_valor
    )
  );

  return pg_catalog.jsonb_build_object(
    'reserva_id', v_reserva_id,
    'ok', true,
    'estado', 'verificacao_pendente'
  );
end;
$$;

-- Atualiza nao_encontrei para aceitar também verificacao_pendente -> nao_localizado (D-13.11).
create or replace function interno.conciliar_nao_encontrei(
  p_bolao public.bolao,
  p_item jsonb,
  p_ator uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_reserva_id uuid;
  v_reserva public.reserva;
  v_part public.participante;
  v_pag public.pagamento;
  v_novo_estado text;
  v_occ int;
begin
  begin
    v_reserva_id := (p_item ->> 'reserva_id')::uuid;
  exception when others then
    perform interno.falhar('reserva_inexistente');
  end;
  if v_reserva_id is null then
    perform interno.falhar('reserva_inexistente');
  end if;

  select r.* into v_reserva
    from public.reserva r
   where r.id = v_reserva_id and r.bolao_id = p_bolao.id;
  if not found then
    perform interno.falhar('reserva_inexistente');
  end if;

  select pa.* into v_part from public.participante pa where pa.id = v_reserva.participante_id;

  select p.* into v_pag
    from public.pagamento p
   where p.reserva_id = v_reserva_id
     and p.estado in ('informado', 'verificacao_pendente')
   order by (p.estado = 'verificacao_pendente') desc, p.criado_em desc, p.id desc
   limit 1;
  if not found then
    perform interno.falhar('estado_pagamento_invalido');
  end if;

  v_novo_estado := case when v_pag.estado = 'verificacao_pendente' then 'nao_localizado'
                        else 'aguardando' end;

  update public.pagamento p
     set estado = v_novo_estado,
         nota = coalesce(p_item ->> 'nota', p.nota)
   where p.id = v_pag.id;

  select pg_catalog.count(*)::int + 1 into v_occ
    from public.evento_auditoria e
   where e.bolao_id = p_bolao.id and e.tipo = 'pagamento_nao_localizado';

  perform public.registrar_evento(
    p_bolao.id, 'pagamento_nao_localizado', p_ator,
    pg_catalog.jsonb_build_object('pagamento_id', v_pag.id)
  );

  perform interno.enfileirar_aviso(
    v_part.perfil_id,
    'pagamento_nao_localizado',
    p_bolao.id,
    'pagamento:' || v_pag.id::text || ':nao_localizado:' || v_occ::text,
    pg_catalog.jsonb_build_object(
      'valor_ct', v_pag.valor_esperado_ct,
      'reserva_id', v_reserva_id::text
    )
  );

  return pg_catalog.jsonb_build_object(
    'reserva_id', v_reserva_id,
    'ok', true,
    'estado', v_novo_estado
  );
end;
$$;

-- Atualiza o despacho da RPC principal com desfazer e achei_pix.
create or replace function public.conciliar_pagamentos_manuais(
  p_bolao_id uuid,
  p_itens jsonb,
  p_chave text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_perfil uuid;
  v_escopo text;
  v_item jsonb;
  v_decisao text;
  v_res_item jsonb;
  v_itens_res jsonb := '[]'::jsonb;
  v_resultado jsonb;
begin
  b := public.travar_bolao(p_bolao_id);
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  v_perfil := interno.perfil_atual();

  if p_chave is null or pg_catalog.char_length(p_chave) not between 8 and 200 then
    perform interno.falhar('chave_invalida');
  end if;
  if p_itens is null or pg_catalog.jsonb_typeof(p_itens) <> 'array' then
    perform interno.falhar('campo_invalido');
  end if;

  v_escopo := 'conciliar_pagamentos_manuais:' || p_bolao_id::text;
  if not public.executar_idempotente(p_chave, v_escopo, p_itens) then
    return interno.resultado_comando(p_chave, v_escopo);
  end if;

  for v_item in
    select value from pg_catalog.jsonb_array_elements(p_itens)
  loop
    v_decisao := v_item ->> 'decisao';
    begin
      if v_decisao = 'confirmar' then
        v_res_item := interno.conciliar_confirmar(b, v_item, v_perfil);
      elsif v_decisao = 'nao_encontrei' then
        v_res_item := interno.conciliar_nao_encontrei(b, v_item, v_perfil);
      elsif v_decisao = 'divergente' then
        v_res_item := interno.conciliar_divergente(b, v_item, v_perfil);
      elsif v_decisao = 'desfazer' then
        v_res_item := interno.conciliar_desfazer(b, v_item, v_perfil);
      elsif v_decisao = 'achei_pix' then
        v_res_item := interno.conciliar_achei_pix(b, v_item, v_perfil);
      else
        perform interno.falhar('decisao_invalida');
      end if;
    exception when sqlstate 'P0001' then
      v_res_item := pg_catalog.jsonb_build_object(
        'reserva_id', v_item ->> 'reserva_id',
        'ok', false,
        'erro', sqlerrm
      );
    end;
    v_itens_res := v_itens_res || pg_catalog.jsonb_build_array(v_res_item);
  end loop;

  v_resultado := pg_catalog.jsonb_build_object('itens', v_itens_res);
  perform interno.gravar_resultado_comando(p_chave, v_escopo, v_resultado);
  return v_resultado;
end;
$$;

revoke execute on function
  interno.conciliar_desfazer(public.bolao, jsonb, uuid),
  interno.conciliar_achei_pix(public.bolao, jsonb, uuid)
  from public, anon, authenticated;
