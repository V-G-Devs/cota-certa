-- F16.11 (PGX-364): leituras das telas D02 e D04 do modo automático (beta).
-- D02 acompanha o pagamento em tempo real: cada mudança de estado de um pagamento do AbacatePay manda
-- o Broadcast `pagamento_atualizado` no canal privado `bolao:<id>` (política de membros da F08), só
-- com pagamento_id e estado (sem nome, telefone ou valor). O app relê o estado pela RPC
-- estado_pagamento_reserva, que confere quem pede.
-- D04 lê recebido menos taxas a partir dos pagamentos confirmados (não lê o saldo real, 01 §9) e o
-- alerta de webhook sem resposta: confirmações só pela reconciliação e nenhum webhook processado do
-- bolão há mais de 15 min. Com a flag `abacatepay_beta` desligada, o resumo responde recurso_desligado.

create function interno.pagamento_automatico_broadcast()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.meio = 'pix_abacatepay' and new.estado is distinct from old.estado then
    perform realtime.send(
      pg_catalog.jsonb_build_object('pagamento_id', new.id, 'estado', new.estado),
      'pagamento_atualizado', 'bolao:' || new.bolao_id::text, true);
  end if;
  return null;
end;
$$;
revoke execute on function interno.pagamento_automatico_broadcast() from public, anon, authenticated, service_role;

create trigger pagamento_automatico_broadcast
  after update of estado on public.pagamento
  for each row execute function interno.pagamento_automatico_broadcast();

-- Último pagamento da reserva: o titular ou a organização do bolão leem.
create function public.estado_pagamento_reserva(p_reserva_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_reserva public.reserva;
  v_titular uuid;
  v_pag public.pagamento;
begin
  select r.* into v_reserva from public.reserva r where r.id = p_reserva_id;
  if not found then
    perform interno.falhar('reserva_inexistente');
  end if;
  select pa.perfil_id into v_titular from public.participante pa where pa.id = v_reserva.participante_id;
  if v_titular is distinct from v_perfil
     and not interno.tem_papel(v_reserva.bolao_id, array['organizador', 'coorganizador']) then
    perform interno.falhar('sem_permissao');
  end if;
  select p.* into v_pag from public.pagamento p
   where p.reserva_id = p_reserva_id
   order by (p.estado = 'confirmado') desc, p.criado_em desc
   limit 1;
  return pg_catalog.jsonb_build_object(
    'pagamento_id', v_pag.id,
    'estado', v_pag.estado,
    'meio', v_pag.meio,
    'confirmado_em', v_pag.confirmado_em);
end;
$$;
comment on function public.estado_pagamento_reserva(uuid) is 'rpc:autenticado';
revoke execute on function public.estado_pagamento_reserva(uuid) from public, anon;
grant execute on function public.estado_pagamento_reserva(uuid) to authenticated;

create function public.resumo_abacatepay_bolao(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_modo text;
  v_recebido bigint;
  v_taxas bigint;
  v_ultimo_webhook timestamptz;
  v_reconciliado_desde timestamptz;
  v_alerta int;
begin
  if not interno.tem_papel(p_bolao_id, array['organizador', 'coorganizador']) then
    perform interno.falhar('sem_permissao');
  end if;
  if not interno.recurso_ligado(null, 'abacatepay_beta') then
    perform interno.falhar('recurso_desligado');
  end if;
  select b.modo_pix into v_modo from public.bolao b where b.id = p_bolao_id;

  select coalesce(sum(p.valor_recebido_ct), 0), coalesce(sum(p.taxa_ct), 0)
    into v_recebido, v_taxas
    from public.pagamento p
   where p.bolao_id = p_bolao_id and p.meio = 'pix_abacatepay' and p.estado = 'confirmado';

  select max(e.processada_em) into v_ultimo_webhook
    from public.entrada_webhook e
    join public.pagamento p on p.cobranca_ref = e.cobranca_ref and p.conta_ref = e.conta_ref
   where p.bolao_id = p_bolao_id and e.estado = 'processada';

  -- Confirmados sem nenhum webhook autenticado da cobrança: vieram da reconciliação.
  select min(coalesce(p.pago_em, p.confirmado_em)) into v_reconciliado_desde
    from public.pagamento p
   where p.bolao_id = p_bolao_id and p.meio = 'pix_abacatepay' and p.estado = 'confirmado'
     and p.confirmado_em > coalesce(v_ultimo_webhook, '-infinity'::timestamptz)
     and not exists (select 1 from public.entrada_webhook e
                      where e.cobranca_ref = p.cobranca_ref and e.conta_ref = p.conta_ref
                        and e.estado <> 'quarentena');

  if v_reconciliado_desde is not null then
    v_alerta := floor(extract(epoch from (interno.agora() - coalesce(v_ultimo_webhook, v_reconciliado_desde))) / 60);
    if v_alerta < 15 then
      v_alerta := null;
    end if;
  end if;

  return pg_catalog.jsonb_build_object(
    'modo_pix', v_modo,
    'recebido_ct', v_recebido,
    'taxas_ct', v_taxas,
    'webhook_sem_resposta_min', v_alerta);
end;
$$;
comment on function public.resumo_abacatepay_bolao(uuid) is 'rpc:autenticado';
revoke execute on function public.resumo_abacatepay_bolao(uuid) from public, anon;
grant execute on function public.resumo_abacatepay_bolao(uuid) to authenticated;
