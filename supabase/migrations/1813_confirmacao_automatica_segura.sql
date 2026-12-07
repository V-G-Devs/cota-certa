-- PGX-402: confirmação automática segura contra a conciliação manual, o segundo recebimento, a
-- expiração e o corte (revisão S1, S2, S5, S7/E2).
-- S1: com meio explícito, a conciliação manual não confirma nem reclassifica a cobrança do
--     AbacatePay; o recebimento manual vira tentativa própria. Sem meio, confirma a tentativa
--     automática e mantém o meio (o webhook depois só completa taxa e pago_em).
-- S2: Pix de uma cobrança cuja reserva já tem outra tentativa confirmada vira segundo recebimento:
--     devolução pendente, sem realocar (antes abortava no índice de alocação ativa).
-- S5: fora do prazo não cria segundo ajuste se o mesmo pagamento já tem devolução ("Achei o Pix").
-- S7/E2: a reconciliação continua olhando tentativas expiradas, canceladas e em verificação até 30 min
--     depois do vencimento; um Pix pago nelas vai para a devolução. Resposta perdida na criação
--     também é recuperável depois da expiração local.

insert into public.modelo_aviso (tipo, titulo, corpo, link) values
  ('pix_automatico_duplicado', 'Pix a mais no {bolao}',
   'Chegou um Pix automático para uma reserva que já estava paga. Devolva pelo banco e registre.',
   '/bolao/{bolao_id}/devolucoes')
on conflict (tipo) do nothing;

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
     -- Revisão S1: com meio explícito (dinheiro, autodeclarado, pix_chave), a cobrança do AbacatePay
     -- não é reclassificada: o recebimento manual vira tentativa própria e a automática é cancelada.
     -- Se o Pix dela cair depois, aplicar_pagamento_verificado registra um segundo recebimento.
     and (p.meio is distinct from 'pix_abacatepay'
          or not (p_item ? 'meio' and nullif(p_item ->> 'meio', '') is not null))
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
         meio = case when p.meio = 'pix_abacatepay' then p.meio
                     when p_item ? 'meio' and nullif(p_item ->> 'meio', '') is not null then v_meio
                     else p.meio end,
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
  -- Se o organizador já registrou este Pix ("Achei o Pix", F06) ou outra devolução dele existe, é o
  -- mesmo fato financeiro: nada de segundo ajuste (revisão S5).
  if exists (select 1 from public.ajuste_cota a where a.pagamento_id = v_pag.id and a.estado <> 'cancelado') then
    return 'fora_do_prazo';
  end if;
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

create or replace function interno.cobrancas_para_reconciliar(p_limite int)
returns table (pagamento_id uuid, cobranca_ref text, conexao_id uuid, expira_em timestamptz,
  entrada_recebida_em timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.cobranca_ref, p.conta_ref::uuid, p.expira_em,
         (select min(e.recebida_em) from public.entrada_webhook e
           where e.cobranca_ref = p.cobranca_ref and e.conta_ref = p.conta_ref and e.estado <> 'quarentena')
    from public.pagamento p
   where p.meio = 'pix_abacatepay' and p.cobranca_ref is not null and p.conta_ref is not null
     and p.estado in ('aguardando', 'informado', 'verificando', 'verificacao_pendente', 'expirado', 'cancelado')
     and p.expira_em + interval '30 minutes' > pg_catalog.now()
     and not exists (select 1 from public.ajuste_cota a
                      where a.pagamento_id = p.id and a.chave_fato = 'duplicado:' || p.id::text)
   order by p.criado_em
   limit greatest(coalesce(p_limite, 0), 0);
$$;

create or replace function interno.pagamentos_sem_cobranca(p_desde timestamptz)
returns setof public.pagamento
language sql
stable
security definer
set search_path = ''
as $$
  select p.*
    from public.pagamento p
    join public.bolao b on b.id = p.bolao_id
    join public.chave_pix_historico k on k.id = p.recebedor_versao_id
   where b.modo_pix = 'automatico' and k.conexao_id is not null
     and p.cobranca_ref is null and p.estado in ('aguardando', 'expirado') and p.criado_em >= p_desde
   order by p.criado_em;
$$;

create or replace function interno.registrar_cobranca_externa(p_pagamento_id uuid, p_cobranca_ref text, p_conta_ref text,
  p_expira_em timestamptz, p_taxa_ct bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_pag public.pagamento;
begin
  if coalesce(pg_catalog.btrim(p_cobranca_ref), '') = '' or coalesce(pg_catalog.btrim(p_conta_ref), '') = '' then
    perform interno.falhar('campo_invalido', 'cobranca_ref');
  end if;
  select * into v_pag from public.pagamento p where p.id = p_pagamento_id for update;
  if v_pag.id is null then
    perform interno.falhar('pagamento_inexistente');
  end if;
  if v_pag.cobranca_ref is not null then
    if v_pag.cobranca_ref = p_cobranca_ref and v_pag.conta_ref = p_conta_ref then
      return;
    end if;
    perform interno.falhar('cobranca_ja_registrada');
  end if;
  -- E2: a resposta da criação pode se perder e a tentativa expirar antes da reconciliação.
  if v_pag.estado not in ('aguardando', 'informado', 'expirado') then
    perform interno.falhar('pagamento_nao_aguarda');
  end if;
  update public.pagamento p
     set meio = 'pix_abacatepay', cobranca_ref = p_cobranca_ref, conta_ref = p_conta_ref,
         taxa_ct = p_taxa_ct,
         expira_em = least(coalesce(p_expira_em, p.expira_em), coalesce(p.expira_em, p_expira_em))
   where p.id = p_pagamento_id;
end;
$$;
