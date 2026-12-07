-- F16.8 (PGX-364): confirmação automática do Pix depois da reconsulta ao AbacatePay (beta, D-07).
-- Chamada pelo webhook_cota e pela reconciliação (service_role). Nunca confirma só pelo webhook: a
-- Edge reconsulta e passa o valor e o status vistos no provedor.
-- Janela da D-01 pelo instante em que o evento autenticado chegou (L-75): aberto, ou fechado com
-- p_pago_em < conciliacao_ate e conciliação ainda não finalizada. Fora disso (L-06), o pagamento fica
-- confirmado sem alocação, com devolução pendente, ocorrência financeira e aviso ao organizador.
-- Mesma ordem de travas da conciliação manual: bolão → pagamento/reserva → cotas → auditoria.
-- interno.conciliar_confirmar (F06/F08) não muda: o caminho manual é crítico no lançamento. A parte
-- comum (alocação, travar combinados, evento, aviso) fica em interno.efetivar_pagamento_confirmado;
-- passar a conciliação manual a usá-la é pendência registrada no plano da F16.

insert into public.modelo_aviso (tipo, titulo, corpo, link) values
  ('pix_automatico_divergente', 'Pix com valor diferente no {bolao}',
   'O AbacatePay recebeu {valor_recebido_ct} em vez de {valor_ct}. Nenhuma cota foi confirmada. Confira e fale com a pessoa.',
   '/bolao/{bolao_id}/pessoas'),
  ('pix_automatico_divergente_titular', 'Confira seu Pix no {bolao}',
   'Seu Pix de {valor_recebido_ct} chegou com valor diferente de {valor_ct}. Fale com o organizador.',
   '/bolao/{bolao_id}/pix/{reserva_id}'),
  ('pix_fora_do_prazo', 'Pix recebido fora do prazo no {bolao}',
   'Pix recebido fora do prazo. Devolva pelo banco e registre.', '/bolao/{bolao_id}/devolucoes')
on conflict (tipo) do nothing;

-- Parte comum da confirmação de um pagamento já marcado como confirmado: cancela as outras tentativas
-- da reserva, aloca as cotas, marca pagas, trava os combinados na primeira vez, registra o evento e avisa.
create function interno.efetivar_pagamento_confirmado(p_bolao_id uuid, p_pagamento_id uuid, p_ator uuid,
  p_origem text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_pag public.pagamento;
  v_titular uuid;
  v_numeros int[];
begin
  select * into v_pag from public.pagamento p where p.id = p_pagamento_id;
  update public.pagamento p set estado = 'cancelado'
   where p.reserva_id = v_pag.reserva_id and p.id <> v_pag.id
     and p.estado in ('criado', 'aguardando', 'informado', 'divergente');

  insert into public.pagamento_cota (pagamento_id, cota_id, valor_alocado_ct, ativo)
  select v_pag.id, c.id, c.valor_ct, true from public.cota c where c.reserva_id = v_pag.reserva_id
  on conflict (pagamento_id, cota_id) do update set ativo = true, valor_alocado_ct = excluded.valor_alocado_ct;
  update public.cota c set estado = 'paga' where c.reserva_id = v_pag.reserva_id;

  if not exists (select 1 from public.combinado_versao cv where cv.bolao_id = p_bolao_id and cv.travado_em is not null) then
    update public.combinado_versao cv set travado_em = interno.agora()
     where cv.bolao_id = p_bolao_id and cv.travado_em is null;
    perform public.registrar_evento(p_bolao_id, 'regras_travadas', p_ator, '{}'::jsonb);
  end if;

  select coalesce(pg_catalog.array_agg(c.numero order by c.numero), '{}'::int[]) into v_numeros
    from public.cota c where c.reserva_id = v_pag.reserva_id;
  perform public.registrar_evento(p_bolao_id, 'pagamento_confirmado', p_ator,
    pg_catalog.jsonb_build_object('cotas', pg_catalog.to_jsonb(v_numeros), 'meio', v_pag.meio, 'origem', p_origem));

  select pa.perfil_id into v_titular
    from public.reserva r join public.participante pa on pa.id = r.participante_id where r.id = v_pag.reserva_id;
  perform interno.enfileirar_aviso(v_titular, 'cota_confirmada', p_bolao_id,
    'pagamento:' || v_pag.id::text || ':confirmado');
end;
$$;

create function interno.aplicar_pagamento_verificado(p_cobranca_ref text, p_valor_ct bigint, p_taxa_ct bigint,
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
  v_pago_em timestamptz := coalesce(p_pago_em, interno.agora());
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
    return 'ja_confirmado';
  end if;

  -- Valor diferente do esperado: nada alocado; avisa os dois lados uma vez.
  if p_valor_ct is distinct from v_pag.valor_esperado_ct then
    if v_pag.estado = 'divergente' and v_pag.valor_recebido_ct is not distinct from p_valor_ct then
      return 'divergente';
    end if;
    update public.pagamento p
       set estado = 'divergente', valor_recebido_ct = p_valor_ct, taxa_ct = p_taxa_ct, pago_em = v_pago_em
     where p.id = v_pag.id;
    perform public.registrar_evento(b.id, 'pagamento_divergente', null,
      pg_catalog.jsonb_build_object('pagamento_id', v_pag.id, 'valor_recebido_ct', p_valor_ct, 'origem', 'automatica'));
    perform interno.enfileirar_aviso(b.organizador_id, 'pix_automatico_divergente', b.id,
      'pagamento:' || v_pag.id::text || ':divergente_auto',
      pg_catalog.jsonb_build_object('valor_ct', v_pag.valor_esperado_ct, 'valor_recebido_ct', p_valor_ct));
    perform interno.enfileirar_aviso(v_titular, 'pix_automatico_divergente_titular', b.id,
      'pagamento:' || v_pag.id::text || ':divergente_auto',
      pg_catalog.jsonb_build_object('valor_ct', v_pag.valor_esperado_ct, 'valor_recebido_ct', p_valor_ct,
        'reserva_id', v_reserva.id::text));
    return 'divergente';
  end if;

  select exists (select 1 from public.fechamento f where f.bolao_id = b.id and f.finalizado_em is not null)
    into v_finalizado;

  update public.pagamento p
     set estado = 'confirmado', valor_recebido_ct = p_valor_ct, taxa_ct = p_taxa_ct,
         pago_em = v_pago_em, confirmado_em = interno.agora(), confirmado_por = null
   where p.id = v_pag.id;

  if v_reserva.estado = 'ativa' and (
       b.estado = 'aberto'
       or (b.estado = 'fechado' and not v_finalizado and b.conciliacao_ate is not null
           and v_pago_em < b.conciliacao_ate)) then
    perform interno.efetivar_pagamento_confirmado(b.id, v_pag.id, null, 'automatica');
    return 'confirmado';
  end if;

  -- Fora do prazo (L-06, D-01): dinheiro recebido, sem cota. O organizador devolve pelo banco.
  insert into public.ajuste_cota (bolao_id, reserva_id, pagamento_id, tipo, valor_ct, estado,
    titular_origem_id, motivo, chave_fato)
  values (b.id, v_reserva.id, v_pag.id, 'fora_do_jogo', p_valor_ct, 'pendente',
    v_reserva.participante_id, 'Pix automático recebido fora do prazo', 'fora_do_prazo:' || v_pag.id::text)
  on conflict (bolao_id, chave_fato) do nothing;
  perform interno.abrir_ocorrencia_sistema(b.id, 'financeira', 'alta',
    pg_catalog.jsonb_build_object('pagamento_id', v_pag.id, 'motivo', 'pix_fora_do_prazo', 'entrada_id', p_entrada_id));
  perform public.registrar_evento(b.id, 'devolucao_pendente', null,
    pg_catalog.jsonb_build_object('pagamento_id', v_pag.id, 'valor_ct', p_valor_ct, 'origem', 'automatica'));
  perform interno.enfileirar_aviso(b.organizador_id, 'pix_fora_do_prazo', b.id,
    'pagamento:' || v_pag.id::text || ':fora_do_prazo');
  return 'fora_do_prazo';
end;
$$;

revoke execute on function interno.efetivar_pagamento_confirmado(uuid, uuid, uuid, text)
  from public, anon, authenticated, service_role;
revoke execute on function interno.aplicar_pagamento_verificado(text, bigint, bigint, timestamptz, uuid)
  from public, anon, authenticated;
grant execute on function interno.aplicar_pagamento_verificado(text, bigint, bigint, timestamptz, uuid) to service_role;
