-- F08.7: conciliação pós-corte integrada ao relógio interno.agora() e suporte a pagamento_id
-- (mantendo 100% de compatibilidade com F06), mais leitura de devoluções por papel (X15).

-- Se o item vier com pagamento_id (sem reserva_id), resolve a reserva_id do mesmo bolão.
create function interno.normalizar_item_conciliacao(p_bolao_id uuid, p_item jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_pag_id uuid;
  v_res_id uuid;
begin
  if p_item ? 'reserva_id' and nullif(p_item ->> 'reserva_id', '') is not null then
    return p_item;
  end if;
  if p_item ? 'pagamento_id' and nullif(p_item ->> 'pagamento_id', '') is not null then
    begin
      v_pag_id := (p_item ->> 'pagamento_id')::uuid;
    exception when others then
      return p_item;
    end;
    select p.reserva_id into v_res_id
      from public.pagamento p
     where p.id = v_pag_id and p.bolao_id = p_bolao_id;
    if v_res_id is not null then
      return p_item || pg_catalog.jsonb_build_object('reserva_id', v_res_id::text);
    end if;
  end if;
  return p_item;
end;
$$;

-- Atualiza conciliar_confirmar para usar interno.agora() e respeitar fechamento.finalizado_em.
create or replace function interno.conciliar_confirmar(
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
  v_finalizado boolean;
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

  select exists (
    select 1 from public.fechamento f
     where f.bolao_id = p_bolao.id and f.finalizado_em is not null
  ) into v_finalizado;

  -- Janela: aberto ou fechado antes de conciliacao_ate e ainda não finalizado (D-01, Review Focus 3).
  if not (
    p_bolao.estado = 'aberto'
    or (
      p_bolao.estado = 'fechado'
      and not v_finalizado
      and p_bolao.conciliacao_ate is not null
      and interno.agora() < p_bolao.conciliacao_ate
    )
  ) then
    perform interno.falhar('prazo_conciliacao_encerrado');
  end if;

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
         confirmado_em = interno.agora(),
         pago_em = coalesce(p.pago_em, interno.agora()),
         nota = coalesce(p_item ->> 'nota', p.nota)
   where p.id = v_pag.id
   returning * into v_pag;

  update public.pagamento p
     set estado = 'cancelado'
   where p.reserva_id = v_reserva_id
     and p.id <> v_pag.id
     and p.estado in ('criado', 'aguardando', 'informado', 'divergente');

  insert into public.pagamento_cota (pagamento_id, cota_id, valor_alocado_ct, ativo)
  select v_pag.id, c.id, c.valor_ct, true
    from public.cota c
   where c.reserva_id = v_reserva_id
  on conflict (pagamento_id, cota_id)
  do update set ativo = true, valor_alocado_ct = excluded.valor_alocado_ct;

  update public.cota c
     set estado = 'paga'
   where c.reserva_id = v_reserva_id;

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
    on conflict (bolao_id, chave_fato) do update
       set valor_ct = excluded.valor_ct,
           valor_devolvido_ct = 0,
           estado = 'pendente'
     where public.ajuste_cota.estado = 'cancelado';
  end if;

  if not exists (
    select 1 from public.combinado_versao cv
     where cv.bolao_id = p_bolao.id and cv.travado_em is not null
  ) then
    update public.combinado_versao cv
       set travado_em = interno.agora()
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

-- Atualiza conciliar_divergente para usar interno.agora() e respeitar fechamento.finalizado_em.
create or replace function interno.conciliar_divergente(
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
  v_finalizado boolean;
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

  select exists (
    select 1 from public.fechamento f
     where f.bolao_id = p_bolao.id and f.finalizado_em is not null
  ) into v_finalizado;

  if not (
    p_bolao.estado = 'aberto'
    or (
      p_bolao.estado = 'fechado'
      and not v_finalizado
      and p_bolao.conciliacao_ate is not null
      and interno.agora() < p_bolao.conciliacao_ate
    )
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

-- Atualiza conciliar_desfazer para usar interno.agora() e respeitar fechamento.finalizado_em.
create or replace function interno.conciliar_desfazer(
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
  v_finalizado boolean;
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

  select exists (
    select 1 from public.fechamento f
     where f.bolao_id = p_bolao.id and f.finalizado_em is not null
  ) into v_finalizado;

  if not (
    p_bolao.estado = 'aberto'
    or (
      p_bolao.estado = 'fechado'
      and not v_finalizado
      and p_bolao.conciliacao_ate is not null
      and interno.agora() < p_bolao.conciliacao_ate
    )
  ) then
    perform interno.falhar('prazo_desfazer_encerrado');
  end if;

  if v_reserva.estado <> 'ativa' then
    perform interno.falhar('reserva_nao_ativa');
  end if;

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

-- Atualiza a RPC principal para normalizar pagamento_id -> reserva_id antes do despacho.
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
  v_item_norm jsonb;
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
    v_item_norm := interno.normalizar_item_conciliacao(p_bolao_id, v_item);
    v_decisao := v_item_norm ->> 'decisao';
    begin
      if v_decisao = 'confirmar' then
        v_res_item := interno.conciliar_confirmar(b, v_item_norm, v_perfil);
      elsif v_decisao = 'nao_encontrei' then
        v_res_item := interno.conciliar_nao_encontrei(b, v_item_norm, v_perfil);
      elsif v_decisao = 'divergente' then
        v_res_item := interno.conciliar_divergente(b, v_item_norm, v_perfil);
      elsif v_decisao = 'desfazer' then
        v_res_item := interno.conciliar_desfazer(b, v_item_norm, v_perfil);
      elsif v_decisao = 'achei_pix' then
        v_res_item := interno.conciliar_achei_pix(b, v_item_norm, v_perfil);
      else
        perform interno.falhar('decisao_invalida');
      end if;
    exception when sqlstate 'P0001' then
      v_res_item := pg_catalog.jsonb_build_object(
        'reserva_id', v_item_norm ->> 'reserva_id',
        'ok', false,
        'erro', sqlerrm
      );
      if v_item ? 'pagamento_id' then
        v_res_item := v_res_item || pg_catalog.jsonb_build_object('pagamento_id', v_item ->> 'pagamento_id');
      end if;
    end;
    v_itens_res := v_itens_res || pg_catalog.jsonb_build_array(v_res_item);
  end loop;

  v_resultado := pg_catalog.jsonb_build_object('itens', v_itens_res);
  perform interno.gravar_resultado_comando(p_chave, v_escopo, v_resultado);
  return v_resultado;
end;
$$;

comment on function public.conciliar_pagamentos_manuais(uuid, jsonb, text) is 'rpc:autenticado';

-- Leitura de devoluções (X15 mínima): organizador vê todas; titular vê só as próprias;
-- co-organizador e não membros recebem sem_permissao. Seleção explícita sem telefone/CPF/comprovante.
create function public.ler_devolucoes(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_perfil uuid;
  v_eh_org boolean;
  v_eh_coorg boolean;
  v_eh_part boolean;
  v_resultado jsonb;
begin
  if not exists (select 1 from public.bolao b where b.id = p_bolao_id) then
    perform interno.falhar('bolao_inexistente');
  end if;

  v_perfil := interno.perfil_atual();
  v_eh_org := interno.tem_papel(p_bolao_id, array['organizador']);
  v_eh_coorg := interno.tem_papel(p_bolao_id, array['coorganizador']);
  v_eh_part := interno.tem_papel(p_bolao_id, array['participante']);

  if not v_eh_org then
    if v_eh_coorg or not v_eh_part then
      perform interno.falhar('sem_permissao');
    end if;
  end if;

  select coalesce(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'ajuste_id', a.id,
        'cota_numero', coalesce(
          c.numero,
          (select min(c2.numero) from public.cota c2 where c2.reserva_id = a.reserva_id)
        ),
        'titular_nome_curto', coalesce(pa.nome_curto, 'Participante'),
        'tipo', a.tipo,
        'valor_devido_ct', a.valor_ct,
        'valor_devolvido_ct', a.valor_devolvido_ct,
        'estado', a.estado
      )
      order by a.criado_em asc, a.id asc
    ),
    '[]'::jsonb
  )
    into v_resultado
    from public.ajuste_cota a
    left join public.cota c on c.id = a.cota_id
    left join public.participante pa on pa.id = a.titular_origem_id
   where a.bolao_id = p_bolao_id
     and a.tipo <> 'transferencia'
     and (v_eh_org or a.titular_origem_perfil_id = v_perfil);

  return v_resultado;
end;
$$;

comment on function public.ler_devolucoes(uuid) is 'rpc:autenticado';

revoke execute on function interno.normalizar_item_conciliacao(uuid, jsonb) from public, anon, authenticated;
revoke execute on function public.ler_devolucoes(uuid) from public, anon, authenticated;
grant execute on function public.ler_devolucoes(uuid) to authenticated;
