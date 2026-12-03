-- F06.4: conciliar_pagamentos_manuais em lote com confirmar, nao_encontrei e divergente.
-- Cada item roda em bloco próprio de exceção (um erro não desfaz os demais).
-- Não chama interno.exigir_sem_suspensao (resolver pagamento nunca fica bloqueado).

create function interno.conciliar_confirmar(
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
  v_chave_vig public.chave_pix_historico;
  v_meio text;
  v_valor_recebido bigint;
  v_numeros int[];
  v_txid text;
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

  -- Janela: aberto ou fechado antes de conciliacao_ate (D-01).
  if not (
    p_bolao.estado = 'aberto'
    or (p_bolao.estado = 'fechado' and p_bolao.conciliacao_ate is not null and pg_catalog.now() < p_bolao.conciliacao_ate)
  ) then
    perform interno.falhar('prazo_conciliacao_encerrado');
  end if;

  -- Já confirmado?
  if exists (
    select 1 from public.pagamento p
     where p.reserva_id = v_reserva_id and p.estado = 'confirmado'
  ) then
    perform interno.falhar('pagamento_ja_confirmado');
  end if;

  if v_reserva.estado <> 'ativa' then
    perform interno.falhar('reserva_nao_ativa');
  end if;

  select pa.* into v_part from public.participante pa where pa.id = v_reserva.participante_id;

  v_meio := coalesce(nullif(p_item ->> 'meio', ''), 'pix_chave');
  if v_meio not in ('pix_chave', 'dinheiro', 'autodeclarado') then
    perform interno.falhar('campo_invalido');
  end if;

  if v_meio = 'autodeclarado' and v_part.perfil_id is distinct from p_bolao.organizador_id then
    perform interno.falhar('autodeclaracao_so_do_organizador');
  end if;

  -- Alvo: tentativa mais recente em aguardando|informado|divergente.
  select p.* into v_pag
    from public.pagamento p
   where p.reserva_id = v_reserva_id
     and p.estado in ('aguardando', 'informado', 'divergente')
   order by p.criado_em desc, p.id desc
   limit 1;

  if not found then
    if v_meio = 'pix_chave' then
      select k.* into v_chave_vig
        from public.chave_pix_historico k
       where k.bolao_id = p_bolao.id
         and k.vigente_desde is not null
         and k.vigente_ate is null
       order by k.versao desc
       limit 1;
      v_txid := interno.proximo_txid(p_bolao.id, v_reserva.id);
    end if;
    insert into public.pagamento (
      bolao_id, reserva_id, recebedor_versao_id, meio, estado,
      valor_esperado_ct, txid, expira_em
    )
    values (
      p_bolao.id, v_reserva.id, v_chave_vig.id, v_meio, 'aguardando',
      v_reserva.total_ct, v_txid, v_reserva.expira_em
    )
    returning * into v_pag;
  end if;

  if p_item ? 'valor_recebido_ct' and p_item -> 'valor_recebido_ct' is not null then
    if pg_catalog.jsonb_typeof(p_item -> 'valor_recebido_ct') <> 'number' then
      perform interno.falhar('campo_invalido');
    end if;
    v_valor_recebido := (p_item ->> 'valor_recebido_ct')::bigint;
  else
    v_valor_recebido := v_pag.valor_esperado_ct;
  end if;

  if v_valor_recebido < v_pag.valor_esperado_ct then
    perform interno.falhar('valor_menor_que_esperado');
  end if;

  update public.pagamento p
     set estado = 'confirmado',
         meio = case when p_item ? 'meio' and nullif(p_item ->> 'meio', '') is not null then v_meio else p.meio end,
         valor_recebido_ct = v_valor_recebido,
         confirmado_por = p_ator,
         confirmado_em = pg_catalog.now(),
         pago_em = coalesce(p.pago_em, pg_catalog.now()),
         nota = coalesce(p_item ->> 'nota', p.nota)
   where p.id = v_pag.id
   returning * into v_pag;

  -- Cancela outras tentativas abertas da mesma reserva.
  update public.pagamento p
     set estado = 'cancelado'
   where p.reserva_id = v_reserva_id
     and p.id <> v_pag.id
     and p.estado in ('criado', 'aguardando', 'informado', 'divergente');

  -- Alocação ativa por cota + estado paga.
  insert into public.pagamento_cota (pagamento_id, cota_id, valor_alocado_ct, ativo)
  select v_pag.id, c.id, c.valor_ct, true
    from public.cota c
   where c.reserva_id = v_reserva_id
  on conflict (pagamento_id, cota_id)
  do update set ativo = true, valor_alocado_ct = excluded.valor_alocado_ct;

  update public.cota c
     set estado = 'paga'
   where c.reserva_id = v_reserva_id;

  -- Pagamento a maior gera ajuste_cota de excesso pendente (L-07).
  if v_valor_recebido > v_pag.valor_esperado_ct then
    insert into public.ajuste_cota (
      bolao_id, reserva_id, pagamento_id, tipo, valor_ct, estado,
      titular_origem_id, motivo, chave_fato
    )
    values (
      p_bolao.id, v_reserva_id, v_pag.id, 'excesso',
      v_valor_recebido - v_pag.valor_esperado_ct, 'pendente',
      v_part.id, 'pagamento a maior', 'excesso:' || v_pag.id::text
    )
    -- Reconfirmação depois de desfazer: o excesso cancelado volta a ficar pendente com o valor novo.
    on conflict (bolao_id, chave_fato) do update
       set valor_ct = excluded.valor_ct,
           valor_devolvido_ct = 0,
           estado = 'pendente'
     where public.ajuste_cota.estado = 'cancelado';
  end if;

  -- Primeira confirmação do bolão trava os combinados uma única vez.
  if not exists (
    select 1 from public.combinado_versao cv
     where cv.bolao_id = p_bolao.id and cv.travado_em is not null
  ) then
    update public.combinado_versao cv
       set travado_em = pg_catalog.now()
     where cv.bolao_id = p_bolao.id and cv.travado_em is null;
    perform public.registrar_evento(p_bolao.id, 'regras_travadas', p_ator, '{}'::jsonb);
  end if;

  select coalesce(pg_catalog.array_agg(c.numero order by c.numero), '{}'::int[])
    into v_numeros
    from public.cota c
   where c.reserva_id = v_reserva_id;

  perform public.registrar_evento(
    p_bolao.id, 'pagamento_confirmado', p_ator,
    pg_catalog.jsonb_build_object(
      'cotas', pg_catalog.to_jsonb(v_numeros),
      'meio', v_pag.meio,
      'origem', 'manual'
    )
  );

  perform interno.enfileirar_aviso(
    v_part.perfil_id,
    'cota_confirmada',
    p_bolao.id,
    'pagamento:' || v_pag.id::text || ':confirmado'
  );

  return pg_catalog.jsonb_build_object(
    'reserva_id', v_reserva_id,
    'ok', true,
    'estado', 'confirmado'
  );
end;
$$;

create function interno.conciliar_nao_encontrei(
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
     and p.estado = 'informado'
   order by p.criado_em desc, p.id desc
   limit 1;
  if not found then
    perform interno.falhar('estado_pagamento_invalido');
  end if;

  -- Volta para aguardando sem mexer em reserva.expira_em (L-09).
  update public.pagamento p
     set estado = 'aguardando',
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
    'estado', 'aguardando'
  );
end;
$$;

create function interno.conciliar_divergente(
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
  v_valor_recebido bigint;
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

  if not (
    p_bolao.estado = 'aberto'
    or (p_bolao.estado = 'fechado' and p_bolao.conciliacao_ate is not null and pg_catalog.now() < p_bolao.conciliacao_ate)
  ) then
    perform interno.falhar('prazo_conciliacao_encerrado');
  end if;

  if not (p_item ? 'valor_recebido_ct')
     or p_item -> 'valor_recebido_ct' is null
     or pg_catalog.jsonb_typeof(p_item -> 'valor_recebido_ct') <> 'number' then
    perform interno.falhar('valor_recebido_obrigatorio');
  end if;
  v_valor_recebido := (p_item ->> 'valor_recebido_ct')::bigint;
  if v_valor_recebido < 0 then
    perform interno.falhar('campo_invalido');
  end if;

  select pa.* into v_part from public.participante pa where pa.id = v_reserva.participante_id;

  select p.* into v_pag
    from public.pagamento p
   where p.reserva_id = v_reserva_id
     and p.estado in ('aguardando', 'informado')
   order by p.criado_em desc, p.id desc
   limit 1;
  if not found then
    perform interno.falhar('estado_pagamento_invalido');
  end if;

  update public.pagamento p
     set estado = 'divergente',
         valor_recebido_ct = v_valor_recebido,
         nota = p_item ->> 'nota'
   where p.id = v_pag.id;

  select pg_catalog.count(*)::int + 1 into v_occ
    from public.evento_auditoria e
   where e.bolao_id = p_bolao.id and e.tipo = 'pagamento_divergente';

  perform public.registrar_evento(
    p_bolao.id, 'pagamento_divergente', p_ator,
    pg_catalog.jsonb_build_object(
      'pagamento_id', v_pag.id,
      'valor_recebido_ct', v_valor_recebido
    )
  );

  perform interno.enfileirar_aviso(
    v_part.perfil_id,
    'pagamento_divergente',
    p_bolao.id,
    'pagamento:' || v_pag.id::text || ':divergente:' || v_occ::text,
    pg_catalog.jsonb_build_object(
      'valor_ct', v_pag.valor_esperado_ct,
      'reserva_id', v_reserva_id::text
    )
  );

  return pg_catalog.jsonb_build_object(
    'reserva_id', v_reserva_id,
    'ok', true,
    'estado', 'divergente'
  );
end;
$$;

create function public.conciliar_pagamentos_manuais(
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

comment on function public.conciliar_pagamentos_manuais(uuid, jsonb, text) is 'rpc:autenticado';

revoke execute on function
  interno.conciliar_confirmar(public.bolao, jsonb, uuid),
  interno.conciliar_nao_encontrei(public.bolao, jsonb, uuid),
  interno.conciliar_divergente(public.bolao, jsonb, uuid)
  from public, anon, authenticated;

revoke execute on function public.conciliar_pagamentos_manuais(uuid, jsonb, text)
  from public, anon, authenticated;
grant execute on function public.conciliar_pagamentos_manuais(uuid, jsonb, text)
  to authenticated;
