-- PGX-406 (S6 e S12): devolução de Pix divergente fora da janela e quarentena por digest.

create or replace function interno.aplicar_pagamento_verificado(p_cobranca_ref text, p_valor_ct bigint, p_taxa_ct bigint,
  p_pago_em timestamptz, p_entrada_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_bolao_id uuid;
  b public.bolao;
  v_pag public.pagamento;
  v_reserva public.reserva;
  v_titular uuid;
  v_finalizado boolean;
  v_na_janela boolean;
  v_pago_em timestamptz := coalesce(p_pago_em, interno.agora());
  v_resultado text := 'fora_do_prazo';
  v_tipo_ajuste text := 'fora_do_jogo';
  v_prefixo_chave text := 'fora_do_prazo:';
begin
  select p.bolao_id into v_bolao_id from public.pagamento p
   where p.cobranca_ref = p_cobranca_ref and p.meio = 'pix_abacatepay'
   order by p.criado_em desc limit 1;
  if v_bolao_id is null then
    return 'cobranca_desconhecida';
  end if;

  b := public.travar_bolao(v_bolao_id);
  select * into v_pag from public.pagamento p
   where p.cobranca_ref = p_cobranca_ref and p.meio = 'pix_abacatepay' and p.bolao_id = v_bolao_id
   order by p.criado_em desc limit 1
   for update;
  select * into v_reserva from public.reserva r where r.id = v_pag.reserva_id;
  select pa.perfil_id into v_titular from public.participante pa where pa.id = v_reserva.participante_id;

  if v_pag.estado in ('confirmado', 'devolvido', 'devolvido_parcial') then
    -- Confirmado à mão antes do webhook (S1): completa só o que o provedor sabe; nada é realocado.
    update public.pagamento p
       set taxa_ct = coalesce(p.taxa_ct, p_taxa_ct), pago_em = coalesce(p.pago_em, v_pago_em)
     where p.id = v_pag.id;
    return 'ja_confirmado';
  end if;

  -- Segundo recebimento (S2): a reserva já tem outra tentativa confirmada (outro meio, ou outra
  -- cobrança). As cotas seguem com a primeira; este Pix vira devolução pendente.
  if exists (select 1 from public.pagamento p
              where p.reserva_id = v_pag.reserva_id and p.id <> v_pag.id and p.estado = 'confirmado') then
    if exists (select 1 from public.ajuste_cota a where a.chave_fato = 'duplicado:' || v_pag.id::text) then
      return 'duplicado';
    end if;
    update public.pagamento p
       set valor_recebido_ct = p_valor_ct, taxa_ct = coalesce(p.taxa_ct, p_taxa_ct), pago_em = v_pago_em
     where p.id = v_pag.id;
    insert into public.ajuste_cota (bolao_id, reserva_id, pagamento_id, tipo, valor_ct, estado,
      titular_origem_id, motivo, chave_fato)
    values (b.id, v_reserva.id, v_pag.id, 'fora_do_jogo', p_valor_ct, 'pendente',
      v_reserva.participante_id, 'Pix automático recebido depois de outra confirmação', 'duplicado:' || v_pag.id::text)
    on conflict (bolao_id, chave_fato) do nothing;
    perform interno.abrir_ocorrencia_sistema(b.id, 'financeira', 'alta',
      pg_catalog.jsonb_build_object('pagamento_id', v_pag.id, 'motivo', 'pix_duplicado', 'entrada_id', p_entrada_id));
    perform public.registrar_evento(b.id, 'devolucao_pendente', null,
      pg_catalog.jsonb_build_object('pagamento_id', v_pag.id, 'valor_ct', p_valor_ct, 'origem', 'automatica'));
    perform interno.enfileirar_aviso(b.organizador_id, 'pix_automatico_duplicado', b.id,
      'pagamento:' || v_pag.id::text || ':duplicado');
    return 'duplicado';
  end if;

  select exists (select 1 from public.fechamento f where f.bolao_id = b.id and f.finalizado_em is not null)
    into v_finalizado;
  v_na_janela := v_reserva.estado = 'ativa' and (
       b.estado = 'aberto'
       or (b.estado = 'fechado' and not v_finalizado and b.conciliacao_ate is not null
           and v_pago_em < b.conciliacao_ate));

  -- Registra o valor divergente sem alocar cotas. Na janela, a conciliação trata o caso.
  if p_valor_ct is distinct from v_pag.valor_esperado_ct then
    if v_pag.estado <> 'divergente' or v_pag.valor_recebido_ct is distinct from p_valor_ct then
      update public.pagamento p
         set estado = 'divergente', valor_recebido_ct = p_valor_ct, taxa_ct = p_taxa_ct, pago_em = v_pago_em
       where p.id = v_pag.id;
      perform public.registrar_evento(b.id, 'pagamento_divergente', null,
        pg_catalog.jsonb_build_object('pagamento_id', v_pag.id, 'valor_recebido_ct', p_valor_ct, 'origem', 'automatica'));
      if v_na_janela then
        perform interno.enfileirar_aviso(b.organizador_id, 'pix_automatico_divergente', b.id,
          'pagamento:' || v_pag.id::text || ':divergente_auto',
          pg_catalog.jsonb_build_object('valor_ct', v_pag.valor_esperado_ct, 'valor_recebido_ct', p_valor_ct));
        perform interno.enfileirar_aviso(v_titular, 'pix_automatico_divergente_titular', b.id,
          'pagamento:' || v_pag.id::text || ':divergente_auto',
          pg_catalog.jsonb_build_object('valor_ct', v_pag.valor_esperado_ct, 'valor_recebido_ct', p_valor_ct,
            'reserva_id', v_reserva.id::text));
      end if;
    end if;
    if v_na_janela or coalesce(p_valor_ct, 0) = 0 then
      return 'divergente';
    end if;

    -- Fora da janela, a devolução é imediata, inclusive para divergências já registradas.
    -- A chave do fechamento evita outra devolução se a conciliação ainda for finalizada.
    v_resultado := 'divergente';
    v_tipo_ajuste := 'devolucao_fora_do_jogo';
    v_prefixo_chave := 'devolucao_fora_do_jogo:';
  else
    update public.pagamento p
       set estado = 'confirmado', valor_recebido_ct = p_valor_ct, taxa_ct = p_taxa_ct,
           pago_em = v_pago_em, confirmado_em = interno.agora(), confirmado_por = null
     where p.id = v_pag.id;
    if v_na_janela then
      perform interno.efetivar_pagamento_confirmado(b.id, v_pag.id, null, 'automatica');
      return 'confirmado';
    end if;
  end if;

  -- Fora do prazo (L-06, D-01): dinheiro recebido, sem cota. O organizador devolve pelo banco.
  -- Se o organizador já registrou este Pix ("Achei o Pix", F06) ou outra devolução dele existe, é o
  -- mesmo fato financeiro: nada de segundo ajuste (revisão S5).
  if exists (select 1 from public.ajuste_cota a where a.pagamento_id = v_pag.id and a.estado <> 'cancelado') then
    return v_resultado;
  end if;
  insert into public.ajuste_cota (bolao_id, reserva_id, pagamento_id, tipo, valor_ct, estado,
    titular_origem_id, motivo, chave_fato)
  values (b.id, v_reserva.id, v_pag.id, v_tipo_ajuste, p_valor_ct, 'pendente',
    v_reserva.participante_id, 'Pix automático recebido fora do prazo', v_prefixo_chave || v_pag.id::text)
  on conflict (bolao_id, chave_fato) do nothing;
  if not found then
    return v_resultado;
  end if;
  perform interno.abrir_ocorrencia_sistema(b.id, 'financeira', 'alta',
    pg_catalog.jsonb_build_object('pagamento_id', v_pag.id, 'motivo', 'pix_fora_do_prazo', 'entrada_id', p_entrada_id));
  perform public.registrar_evento(b.id, 'devolucao_pendente', null,
    pg_catalog.jsonb_build_object('pagamento_id', v_pag.id, 'valor_ct', p_valor_ct, 'origem', 'automatica'));
  perform interno.enfileirar_aviso(b.organizador_id, 'pix_fora_do_prazo', b.id,
    'pagamento:' || v_pag.id::text || ':fora_do_prazo');
  return v_resultado;
end;
$$;

-- O ID original é único por conta para o processamento. Na quarentena, o digest
-- distingue corpos diferentes que chegaram com esse mesmo ID, sem aumentar seu tamanho.
alter table public.entrada_webhook drop constraint entrada_webhook_provedor_ambiente_conta_ref_evento_ref_key;
create unique index entrada_webhook_evento_original_idx
  on public.entrada_webhook (provedor, ambiente, conta_ref, evento_ref) where estado <> 'quarentena';

-- Reconhece reentregas dos conflitos da 1806. Se o mesmo digest já gerou várias
-- entradas, usa a mais antiga como referência e preserva as demais na auditoria.
with conflitos as (
  select distinct on (o.id, q.digest) q.id, o.evento_ref
    from public.entrada_webhook q
    join public.entrada_webhook o on o.provedor = q.provedor and o.ambiente = q.ambiente
      and o.conta_ref = q.conta_ref and o.estado <> 'quarentena'
      and o.evento_ref = pg_catalog.regexp_replace(q.evento_ref, ':conflito:[0-9]+$', '')
   where q.estado = 'quarentena'
   order by o.id, q.digest, q.recebida_em, q.id
)
update public.entrada_webhook q
   set evento_ref = c.evento_ref
  from conflitos c where c.id = q.id;

create unique index entrada_webhook_evento_quarentena_idx
  on public.entrada_webhook (provedor, ambiente, conta_ref, evento_ref, digest) where estado = 'quarentena';

create or replace function interno.registrar_entrada_webhook(p_provedor text, p_ambiente text, p_conta_ref text,
  p_evento_ref text, p_digest bytea, p_tipo text, p_cobranca_ref text, p_payload_min jsonb)
returns table (id uuid, nova boolean, estado text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_existente public.entrada_webhook;
  v_id uuid;
begin
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('entrada_webhook:' || p_conta_ref || ':' || p_evento_ref));
  select * into v_existente from public.entrada_webhook e
   where e.provedor = p_provedor and e.ambiente = p_ambiente and e.conta_ref = p_conta_ref
     and e.evento_ref = p_evento_ref and e.estado <> 'quarentena';
  if v_existente.id is null then
    insert into public.entrada_webhook (provedor, ambiente, conta_ref, evento_ref, digest, tipo, cobranca_ref, payload_min)
    values (p_provedor, p_ambiente, p_conta_ref, p_evento_ref, p_digest, p_tipo, p_cobranca_ref,
            coalesce(p_payload_min, '{}'::jsonb))
    returning entrada_webhook.id into v_id;
    return query select v_id, true, 'recebida'::text;
    return;
  end if;
  if v_existente.digest = p_digest then
    return query select v_existente.id, false, v_existente.estado;
    return;
  end if;

  -- A trava do evento serializa a consulta e a inclusão, inclusive em reentregas concorrentes.
  select e.id into v_id from public.entrada_webhook e
   where e.provedor = p_provedor and e.ambiente = p_ambiente and e.conta_ref = p_conta_ref
     and e.evento_ref = p_evento_ref and e.digest = p_digest and e.estado = 'quarentena';
  if v_id is null then
    insert into public.entrada_webhook (provedor, ambiente, conta_ref, evento_ref, digest, tipo, cobranca_ref,
      payload_min, estado)
    values (p_provedor, p_ambiente, p_conta_ref, p_evento_ref, p_digest, p_tipo,
            p_cobranca_ref, coalesce(p_payload_min, '{}'::jsonb), 'quarentena')
    returning entrada_webhook.id into v_id;
    perform interno.abrir_ocorrencia_sistema(null, 'webhook_quarentena', 'alta',
      pg_catalog.jsonb_build_object('entrada_id', v_id, 'conta_ref', p_conta_ref, 'evento_ref', p_evento_ref));
  end if;
  return query select v_id, false, 'quarentena'::text;
end;
$$;

revoke execute on function interno.aplicar_pagamento_verificado(text, bigint, bigint, timestamptz, uuid),
  interno.registrar_entrada_webhook(text, text, text, text, bytea, text, text, jsonb)
  from public, anon, authenticated;
grant execute on function interno.aplicar_pagamento_verificado(text, bigint, bigint, timestamptz, uuid),
  interno.registrar_entrada_webhook(text, text, text, text, bytea, text, text, jsonb)
  to service_role;
