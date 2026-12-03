-- F08.6: finalizar_conciliacao no corte de 2 h (D-01, D-13.11), congelamento da base elegível,
-- vencimento de reservas sem pagamento confirmado, abertura de verificacao_pendente e
-- devolucao_fora_do_jogo, avisos F14.1 e job pg_cron finalizar_conciliacoes.

-- Acrescenta devolucao_fora_do_jogo e devolucao_cancelamento ao CHECK de ajuste_cota.tipo,
-- mantendo os tipos existentes da F06.
alter table public.ajuste_cota drop constraint if exists ajuste_cota_tipo_check;
alter table public.ajuste_cota add constraint ajuste_cota_tipo_check check (tipo in (
  'desistencia', 'fora_do_jogo', 'verificacao', 'excesso',
  'duplicidade', 'transferencia', 'cancelamento', 'nao_registrado',
  'devolucao_fora_do_jogo', 'devolucao_cancelamento'
));

create function interno.finalizar_conciliacao(p_bolao_id uuid)
returns public.fechamento
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_fech public.fechamento;
  v_agora timestamptz;
  v_cotas_elegiveis int := 0;
  v_cotas_fora int := 0;
  v_total_pago_ct bigint := 0;
  v_orcamento_ct bigint := 0;
  v_base_final_hash bytea;
  v_qtd_verificacao int := 0;
  v_r record;
  v_c record;
  v_qtd_res int;
  v_perfil uuid;
  v_p record;
begin
  b := public.travar_bolao(p_bolao_id);

  if b.estado <> 'fechado' then
    perform interno.falhar('estado_invalido');
  end if;

  select f.* into v_fech
    from public.fechamento f
   where f.bolao_id = p_bolao_id;
  if not found then
    perform interno.falhar('estado_invalido');
  end if;

  -- Idempotência: uma única finalização por bolão.
  if v_fech.finalizado_em is not null then
    return v_fech;
  end if;

  v_agora := interno.agora();
  if b.conciliacao_ate is null or v_agora < b.conciliacao_ate then
    perform interno.falhar('prazo_nao_vencido');
  end if;

  -- (1) Congela a base elegível
  insert into public.cota_elegivel (fechamento_id, cota_id, titular_id, numero, peso, valor_ct)
  select v_fech.id, ba.cota_id, ba.titular_id, ba.numero, ba.peso, ba.valor_ct
    from interno.base_atual(p_bolao_id) ba
  on conflict (fechamento_id, cota_id) do nothing;

  select pg_catalog.count(*)::int, coalesce(pg_catalog.sum(ce.valor_ct), 0)::bigint
    into v_cotas_elegiveis, v_total_pago_ct
    from public.cota_elegivel ce
   where ce.fechamento_id = v_fech.id;

  v_orcamento_ct := greatest(0, v_total_pago_ct - v_fech.taxas_dedutiveis_ct);
  v_base_final_hash := interno.hash_base(p_bolao_id);

  -- (2) Atualiza fechamento com totais congelados e base_final_hash
  update public.fechamento f
     set total_pago_ct = v_total_pago_ct,
         orcamento_ct = v_orcamento_ct,
         base_final_hash = v_base_final_hash,
         finalizado_em = v_agora
   where f.id = v_fech.id
   returning * into v_fech;

  -- (3) Reservas ativas sem cota paga elegível -> expirada
  for v_r in
    select r.id, r.participante_id
      from public.reserva r
     where r.bolao_id = p_bolao_id
       and r.estado = 'ativa'
       and not exists (
         select 1
           from public.cota c
           join public.cota_elegivel ce
             on ce.cota_id = c.id and ce.fechamento_id = v_fech.id
          where c.reserva_id = r.id
       )
     order by r.id
  loop
    update public.reserva r
       set estado = 'expirada'
     where r.id = v_r.id;

    v_qtd_res := 0;
    for v_c in
      select x.id
        from public.cota x
       where x.reserva_id = v_r.id and x.estado <> 'paga'
       order by x.numero
    loop
      perform interno.revogar_verificacao_cota(v_c.id);
      v_qtd_res := v_qtd_res + 1;
    end loop;

    update public.cota x
       set estado = 'livre',
           reserva_id = null,
           titular_id = null,
           nota_compartilhamento = null
     where x.reserva_id = v_r.id and x.estado <> 'paga';

    update public.pagamento p
       set estado = 'expirado'
     where p.reserva_id = v_r.id
       and p.estado in ('criado', 'aguardando');

    v_cotas_fora := v_cotas_fora + v_qtd_res;

    perform public.registrar_evento(
      p_bolao_id,
      'reserva_expirada_no_fechamento',
      null,
      pg_catalog.jsonb_build_object('reserva_id', v_r.id, 'cotas', v_qtd_res)
    );

    select pa.perfil_id into v_perfil
      from public.participante pa
     where pa.id = v_r.participante_id;

    perform interno.enfileirar_aviso(
      v_perfil,
      'cota_fora_do_jogo',
      p_bolao_id,
      'reserva:' || v_r.id::text || ':fora'
    );
  end loop;

  -- (4) Pagamentos 'informado' -> 'verificacao_pendente' (D-13.11)
  for v_p in
    select p.id
      from public.pagamento p
     where p.bolao_id = p_bolao_id
       and p.estado = 'informado'
     order by p.id
  loop
    update public.pagamento p
       set estado = 'verificacao_pendente'
     where p.id = v_p.id;

    perform public.registrar_evento(
      p_bolao_id,
      'verificacao_pendente_aberta',
      null,
      pg_catalog.jsonb_build_object('pagamento_id', v_p.id)
    );

    v_qtd_verificacao := v_qtd_verificacao + 1;
  end loop;

  -- (5) Pagamentos 'divergente' com valor_recebido_ct > 0 e sem cota paga -> devolucao_fora_do_jogo
  for v_p in
    select p.id, p.reserva_id, p.valor_recebido_ct, r.participante_id
      from public.pagamento p
      join public.reserva r on r.id = p.reserva_id
     where p.bolao_id = p_bolao_id
       and p.estado = 'divergente'
       and coalesce(p.valor_recebido_ct, 0) > 0
       and not exists (
         select 1
           from public.cota c
           join public.cota_elegivel ce
             on ce.cota_id = c.id and ce.fechamento_id = v_fech.id
          where c.reserva_id = p.reserva_id
       )
     order by p.id
  loop
    insert into public.ajuste_cota (
      bolao_id, reserva_id, pagamento_id, tipo, valor_ct, estado,
      titular_origem_id, motivo, chave_fato
    )
    values (
      p_bolao_id, v_p.reserva_id, v_p.id, 'devolucao_fora_do_jogo', v_p.valor_recebido_ct, 'pendente',
      v_p.participante_id, 'Pix divergente fora do jogo',
      'devolucao_fora_do_jogo:' || v_p.id::text
    )
    on conflict (bolao_id, chave_fato) do nothing;

    perform public.registrar_evento(
      p_bolao_id,
      'devolucao_pendente',
      null,
      pg_catalog.jsonb_build_object(
        'pagamento_id', v_p.id,
        'tipo', 'devolucao_fora_do_jogo',
        'valor_ct', v_p.valor_recebido_ct
      )
    );
  end loop;

  -- (6) Evento conciliacao_encerrada
  perform public.registrar_evento(
    p_bolao_id,
    'conciliacao_encerrada',
    null,
    pg_catalog.jsonb_build_object(
      'cotas_elegiveis', v_cotas_elegiveis,
      'cotas_fora', v_cotas_fora,
      'total_pago_ct', v_total_pago_ct,
      'orcamento_ct', v_orcamento_ct
    )
  );

  -- (7) Avisos ao organizador
  if v_qtd_verificacao > 0 then
    perform interno.enfileirar_aviso(
      b.organizador_id,
      'verificacao_pendente',
      p_bolao_id,
      'bolao:' || p_bolao_id::text || ':verificacao',
      pg_catalog.jsonb_build_object('quantidade', v_qtd_verificacao)
    );
  end if;

  perform interno.enfileirar_aviso(
    b.organizador_id,
    'jogos_prontos_selar',
    p_bolao_id,
    'bolao:' || p_bolao_id::text || ':selar',
    pg_catalog.jsonb_build_object('selo_limite_em', interno.instante_utc(b.selo_limite_em))
  );

  -- (8) Pede remontagem final com a mesma semente
  perform interno.solicitar_montagem(p_bolao_id, 'final');

  return v_fech;
end;
$$;

create function interno.finalizar_vencidas()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  v_n int := 0;
begin
  for r in
    select b.id
      from public.bolao b
      join public.fechamento f on f.bolao_id = b.id
     where b.estado = 'fechado'
       and f.finalizado_em is null
       and b.conciliacao_ate is not null
       and b.conciliacao_ate <= interno.agora()
     order by b.conciliacao_ate, b.id
  loop
    begin
      perform interno.finalizar_conciliacao(r.id);
      v_n := v_n + 1;
    exception when others then
      null;
    end;
  end loop;
  return v_n;
end;
$$;

revoke execute on function
  interno.finalizar_conciliacao(uuid),
  interno.finalizar_vencidas()
  from public, anon, authenticated;

grant execute on function
  interno.finalizar_conciliacao(uuid),
  interno.finalizar_vencidas()
  to service_role;

select cron.schedule('finalizar_conciliacoes', '* * * * *', 'select interno.finalizar_vencidas()');
