-- F08 (revisão, segunda rodada): pendências deixadas em aberto no PR #14.

-- 1) O prazo das sugestões usa o relógio do servidor `interno.agora()`, o mesmo do fechamento.
--    Antes era now(): o job fechava pelo interno.agora() e a sugestão aceitava pelo now().
create or replace function public.ler_resumo_sugestoes(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_perfil uuid;
  v_part_id uuid;
  v_tem_cota_paga boolean := false;
  v_pessoas int := 0;
  v_total_dezenas int := 0;
  v_minha jsonb := null;
  v_posso_sugerir boolean := false;
  v_res jsonb;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador', 'participante']);
  v_perfil := interno.perfil_atual();

  select x.* into b from public.bolao x where x.id = p_bolao_id;

  select pg_catalog.count(*)::int,
         coalesce(pg_catalog.sum(pg_catalog.array_length(s.dezenas, 1)), 0)::int
    into v_pessoas, v_total_dezenas
    from public.sugestao s
   where s.bolao_id = b.id
     and not s.surpresinha
     and s.dezenas is not null
     and exists (
       select 1
         from public.cota c
        where c.bolao_id = b.id
          and c.titular_id = s.participante_id
          and interno.cota_vale_no_jogo(c)
     );

  select pa.id into v_part_id
    from public.participante pa
   where pa.bolao_id = b.id
     and pa.perfil_id = v_perfil;

  v_tem_cota_paga := v_part_id is not null and exists (
    select 1
      from public.cota c
     where c.bolao_id = b.id
       and c.titular_id = v_part_id
       and interno.cota_vale_no_jogo(c)
  );

  if v_tem_cota_paga then
    select pg_catalog.jsonb_build_object(
             'dezenas', case when s.dezenas is null then null else pg_catalog.to_jsonb(s.dezenas) end,
             'surpresinha', s.surpresinha,
             'atualizada_em', s.atualizada_em
           )
      into v_minha
      from public.sugestao s
     where s.bolao_id = b.id
       and s.participante_id = v_part_id;
  end if;

  v_posso_sugerir := v_tem_cota_paga
    and b.estado = 'aberto'
    and b.fecha_em is not null
    and interno.agora() < b.fecha_em
    and b.modo_numeros = 'sugestoes';

  v_res := pg_catalog.jsonb_build_object(
    'pessoas_que_sugeriram', v_pessoas,
    'total_dezenas', v_total_dezenas,
    'pode_alterar_ate', b.fecha_em,
    'modo', b.modo_numeros,
    'minha', v_minha,
    'posso_sugerir', v_posso_sugerir
  );

  if b.estado in ('fechado', 'montado', 'registrado', 'sorteado', 'rateado', 'encerrado') then
    v_res := v_res || pg_catalog.jsonb_build_object('ranking', interno.ranking_sugestoes(b.id));
  end if;

  return v_res;
end;
$$;

create or replace function public.salvar_sugestao(
  p_bolao_id uuid,
  p_dezenas smallint[] default null,
  p_surpresinha boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  b public.bolao;
  v_cfg public.config_loteria;
  v_part_id uuid;
  v_surpresinha boolean := coalesce(p_surpresinha, false);
  v_dezenas smallint[];
  v_atualizada_em timestamptz;
begin
  b := public.travar_bolao(p_bolao_id);
  perform interno.exigir_sem_suspensao(v_perfil, b.id);

  select pa.id into v_part_id
    from public.participante pa
   where pa.bolao_id = b.id
     and pa.perfil_id = v_perfil
     and exists (
       select 1
         from public.cota c
        where c.bolao_id = b.id
          and c.titular_id = pa.id
          and interno.cota_vale_no_jogo(c)
     );
  if v_part_id is null then
    perform interno.falhar('cota_nao_paga');
  end if;

  if b.modo_numeros is distinct from 'sugestoes' then
    perform interno.falhar('modo_sem_sugestoes');
  end if;

  if b.estado <> 'aberto' or b.fecha_em is null or interno.agora() >= b.fecha_em then
    perform interno.falhar('sugestoes_encerradas');
  end if;

  v_cfg := public.config_vigente(b.id);

  if v_surpresinha then
    v_dezenas := null;
  else
    if p_dezenas is null
       or pg_catalog.array_ndims(p_dezenas) is distinct from 1
       or pg_catalog.array_length(p_dezenas, 1) not between 1 and v_cfg.base
       or exists (
         select 1
           from pg_catalog.unnest(p_dezenas) as t(d)
          where d is null or d < 1 or d > v_cfg.universo
       ) then
      perform interno.falhar('dezenas_invalidas');
    end if;

    select pg_catalog.array_agg(distinct t.d order by t.d)
      into v_dezenas
      from pg_catalog.unnest(p_dezenas) as t(d);

    if pg_catalog.array_length(v_dezenas, 1) <> pg_catalog.array_length(p_dezenas, 1) then
      perform interno.falhar('dezenas_invalidas');
    end if;
  end if;

  insert into public.sugestao (bolao_id, participante_id, dezenas, surpresinha, atualizada_em)
  values (b.id, v_part_id, v_dezenas, v_surpresinha, pg_catalog.now())
  on conflict (bolao_id, participante_id) do update
    set dezenas = excluded.dezenas,
        surpresinha = excluded.surpresinha,
        atualizada_em = excluded.atualizada_em
  returning atualizada_em into v_atualizada_em;

  -- Evento sem dezenas nem ator_ref para não vazar quem sugeriu quando (03 Etapa 6, L-33).
  perform public.registrar_evento(b.id, 'sugestao_salva', null, '{}'::jsonb);

  return pg_catalog.jsonb_build_object(
    'dezenas', case when v_dezenas is null then null else pg_catalog.to_jsonb(v_dezenas) end,
    'surpresinha', v_surpresinha,
    'atualizada_em', v_atualizada_em,
    'pode_alterar_ate', b.fecha_em
  );
end;
$$;

-- 2) Cancelamento com Pix informado e ainda não confirmado (D-13.11): o dinheiro pode ter chegado.
--    O pagamento vira pendência de verificação do organizador (X14 depois do cancelamento); "Achei o
--    Pix" gera a devolução pendente em X15, "Não encontrei" marca nao_localizado. Pix divergente com
--    valor recebido vira devolução direto, com a mesma chave do corte (sem duplicar).
create or replace function public.cancelar_bolao(p_bolao_id uuid, p_motivo text, p_chave text)
returns public.bolao
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_perfil uuid;
  v_motivo text;
  v_escopo text;
  v_cotas_a_devolver int := 0;
  v_total_ct bigint := 0;
  v_ba record;
  v_reserva_id uuid;
  v_pag_id uuid;
  v_p record;
  v_qtd_verificacao int := 0;
  v_ajuste_id uuid;
begin
  b := public.travar_bolao(p_bolao_id);
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  v_perfil := interno.perfil_atual();

  v_motivo := pg_catalog.btrim(coalesce(p_motivo, ''));
  if pg_catalog.char_length(v_motivo) < 5 then
    perform interno.falhar('motivo_obrigatorio');
  end if;

  if p_chave is null or pg_catalog.char_length(p_chave) not between 8 and 200 then
    perform interno.falhar('chave_invalida');
  end if;

  v_escopo := 'cancelar_bolao:' || p_bolao_id::text;
  if not public.executar_idempotente(
    p_chave,
    v_escopo,
    pg_catalog.jsonb_build_object('bolao_id', p_bolao_id::text, 'motivo', v_motivo)
  ) then
    b.semente_cifrada := null;
    return b;
  end if;

  if b.estado = 'montado' then
    if interno.tem_aposta_registrada(p_bolao_id) then
      perform interno.falhar('cancelamento_com_aposta_registrada');
    end if;
  elsif b.estado not in ('rascunho', 'aberto', 'fechado') then
    perform interno.falhar('estado_invalido');
  end if;

  -- Congela config se estava em rascunho (bolao_config_congelada_check).
  update public.bolao x
     set estado = 'cancelado',
         cancelado_motivo = v_motivo,
         config_versao_id = coalesce(x.config_versao_id, (public.config_vigente(p_bolao_id)).id)
   where x.id = p_bolao_id
   returning * into b;

  -- Revoga convites ativos.
  update public.convite c
     set revogado_em = interno.agora()
   where c.bolao_id = p_bolao_id
     and c.revogado_em is null;

  -- Cancela entradas abertas na fila / pedidos de aprovação.
  update public.fila_entrada f
     set estado = 'cancelada',
         decidido_em = interno.agora()
   where f.bolao_id = p_bolao_id
     and f.estado in ('aguardando', 'ofertada');

  -- Uma devolução pendente por cota paga (Review Focus 5).
  for v_ba in
    select ba.cota_id, ba.numero, ba.titular_id, ba.valor_ct
      from interno.base_atual(p_bolao_id) ba
     order by ba.numero asc
  loop
    select c.reserva_id into v_reserva_id
      from public.cota c
     where c.id = v_ba.cota_id;

    select pc.pagamento_id into v_pag_id
      from public.pagamento_cota pc
     where pc.cota_id = v_ba.cota_id and pc.ativo
     limit 1;

    insert into public.ajuste_cota (
      bolao_id, reserva_id, cota_id, pagamento_id, tipo, valor_ct, estado,
      titular_origem_id, motivo, chave_fato
    )
    values (
      p_bolao_id, v_reserva_id, v_ba.cota_id, v_pag_id, 'devolucao_cancelamento', v_ba.valor_ct, 'pendente',
      v_ba.titular_id, v_motivo, 'cancelamento:' || v_ba.cota_id::text
    )
    on conflict (bolao_id, chave_fato) do nothing;

    perform public.registrar_evento(
      p_bolao_id,
      'devolucao_pendente',
      v_perfil,
      pg_catalog.jsonb_build_object(
        'cota_id', v_ba.cota_id,
        'tipo', 'devolucao_cancelamento',
        'valor_ct', v_ba.valor_ct
      )
    );

    v_cotas_a_devolver := v_cotas_a_devolver + 1;
    v_total_ct := v_total_ct + v_ba.valor_ct;
  end loop;

  -- Pix informado e ainda não confirmado: o dinheiro pode ter chegado (D-13.11). Vira pendência de
  -- verificação do organizador; se ele achar no extrato ("Achei o Pix"), nasce a devolução em X15.
  for v_p in
    select p.id
      from public.pagamento p
     where p.bolao_id = p_bolao_id
       and p.estado in ('informado', 'verificando')
     order by p.id
  loop
    update public.pagamento p
       set estado = 'verificacao_pendente'
     where p.id = v_p.id;

    perform public.registrar_evento(
      p_bolao_id,
      'verificacao_pendente_aberta',
      v_perfil,
      pg_catalog.jsonb_build_object('pagamento_id', v_p.id)
    );
    v_qtd_verificacao := v_qtd_verificacao + 1;
  end loop;

  -- Pix divergente com valor recebido e sem cota paga: o valor chegou, devolve. Mesma chave do corte
  -- (finalizar_conciliacao), então não duplica a devolução que o corte já tenha criado.
  for v_p in
    select p.id, p.reserva_id, p.valor_recebido_ct, r.participante_id
      from public.pagamento p
      join public.reserva r on r.id = p.reserva_id
     where p.bolao_id = p_bolao_id
       and p.estado = 'divergente'
       and coalesce(p.valor_recebido_ct, 0) > 0
       and not exists (
         select 1 from public.cota c
          where c.reserva_id = p.reserva_id and c.estado = 'paga'
       )
     order by p.id
  loop
    v_ajuste_id := null;
    insert into public.ajuste_cota (
      bolao_id, reserva_id, pagamento_id, tipo, valor_ct, estado,
      titular_origem_id, motivo, chave_fato
    )
    values (
      p_bolao_id, v_p.reserva_id, v_p.id, 'devolucao_fora_do_jogo', v_p.valor_recebido_ct, 'pendente',
      v_p.participante_id, v_motivo, 'devolucao_fora_do_jogo:' || v_p.id::text
    )
    on conflict (bolao_id, chave_fato) do nothing
    returning id into v_ajuste_id;

    if v_ajuste_id is not null then
      perform public.registrar_evento(
        p_bolao_id,
        'devolucao_pendente',
        v_perfil,
        pg_catalog.jsonb_build_object(
          'pagamento_id', v_p.id,
          'tipo', 'devolucao_fora_do_jogo',
          'valor_ct', v_p.valor_recebido_ct
        )
      );
    end if;
  end loop;

  if v_qtd_verificacao > 0 then
    perform interno.enfileirar_aviso(
      b.organizador_id,
      'verificacao_pendente',
      p_bolao_id,
      'bolao:' || p_bolao_id::text || ':verificacao:cancelamento',
      pg_catalog.jsonb_build_object('quantidade', v_qtd_verificacao)
    );
  end if;

  -- Cancela reservas ativas e pagamentos ainda em aberto (não confirmados).
  update public.reserva r
     set estado = 'cancelada'
   where r.bolao_id = p_bolao_id
     and r.estado = 'ativa';

  update public.pagamento p
     set estado = 'cancelado'
   where p.bolao_id = p_bolao_id
     and p.estado in ('criado', 'aguardando');

  perform public.registrar_evento(
    p_bolao_id,
    'bolao_cancelado',
    v_perfil,
    pg_catalog.jsonb_build_object(
      'motivo', v_motivo,
      'cotas_a_devolver', v_cotas_a_devolver,
      'total_ct', v_total_ct
    )
  );

  perform interno.enfileirar_aviso_membros(
    p_bolao_id,
    'bolao_cancelado',
    'bolao:' || p_bolao_id::text || ':cancelado',
    pg_catalog.jsonb_build_object('motivo', v_motivo),
    array['participante', 'coorganizador']
  );

  perform interno.gravar_resultado_comando(
    p_chave,
    v_escopo,
    pg_catalog.jsonb_build_object('estado', 'cancelado', 'cotas_a_devolver', v_cotas_a_devolver)
  );

  b.semente_cifrada := null;
  return b;
end;
$$;

