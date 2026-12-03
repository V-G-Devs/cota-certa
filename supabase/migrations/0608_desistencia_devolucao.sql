-- F06.8: registrar_desistencia (antes do fechamento, D-13.30) e registrar_devolucao (RF5).

create function public.registrar_desistencia(
  p_reserva_id uuid,
  p_motivo text,
  p_chave text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_reserva public.reserva;
  b public.bolao;
  v_part public.participante;
  v_escopo text;
  v_qtd_cotas int;
  v_devolucao_ct bigint := 0;
  v_pag_conf public.pagamento;
  v_liberou boolean := false;
  v_cota record;
  v_resultado jsonb;
begin
  select r.* into v_reserva from public.reserva r where r.id = p_reserva_id;
  if not found then
    perform interno.falhar('reserva_inexistente');
  end if;

  b := public.travar_bolao(v_reserva.bolao_id);
  select r.* into v_reserva from public.reserva r where r.id = p_reserva_id;

  select pa.* into v_part from public.participante pa where pa.id = v_reserva.participante_id;
  if v_part.perfil_id is distinct from v_perfil then
    perform interno.falhar('sem_permissao');
  end if;

  perform interno.exigir_sem_suspensao(v_perfil, b.id);

  if p_chave is null or pg_catalog.char_length(p_chave) not between 8 and 200 then
    perform interno.falhar('chave_invalida');
  end if;

  v_escopo := 'registrar_desistencia:' || b.id::text;
  if not public.executar_idempotente(
    p_chave, v_escopo,
    pg_catalog.jsonb_build_object('reserva_id', p_reserva_id::text, 'motivo', coalesce(p_motivo, ''))
  ) then
    return interno.resultado_comando(p_chave, v_escopo);
  end if;

  -- D-13.30 e reconciliação item 22: depois do fechamento não há desistência com devolução.
  if b.estado <> 'aberto' or pg_catalog.now() >= b.fecha_em then
    perform interno.falhar('desistencia_apos_fechamento');
  end if;

  if v_reserva.estado <> 'ativa' then
    perform interno.falhar('reserva_nao_ativa');
  end if;

  update public.reserva r
     set estado = 'desistente'
   where r.id = p_reserva_id;

  select pg_catalog.count(*)::int into v_qtd_cotas
    from public.cota c
   where c.reserva_id = p_reserva_id;

  -- Cotas sem pagamento confirmado voltam a livre na hora.
  for v_cota in
    select x.id from public.cota x where x.reserva_id = p_reserva_id and x.estado <> 'paga' order by x.numero
  loop
    perform interno.revogar_verificacao_cota(v_cota.id);
    v_liberou := true;
  end loop;

  if v_liberou then
    update public.cota x
       set estado = 'livre',
           reserva_id = null,
           titular_id = null,
           nota_compartilhamento = null
     where x.reserva_id = p_reserva_id and x.estado <> 'paga';
  end if;

  -- Tentativas em aberto: aguardando -> cancelado; informado|divergente -> verificacao_pendente.
  update public.pagamento p
     set estado = 'cancelado'
   where p.reserva_id = p_reserva_id and p.estado = 'aguardando';

  update public.pagamento p
     set estado = 'verificacao_pendente'
   where p.reserva_id = p_reserva_id and p.estado in ('informado', 'divergente');

  -- Cotas pagas ficam pagas até a devolução ser registrada pelo organizador. Cota já transferida
  -- (D-13.30) é do novo titular: não entra na devolução de quem desistiu.
  select coalesce(pg_catalog.sum(x.valor_ct), 0)::bigint
    into v_devolucao_ct
    from public.cota x
   where x.reserva_id = p_reserva_id and x.estado = 'paga'
     and x.titular_id = v_part.id;

  if v_devolucao_ct > 0 then
    select p.* into v_pag_conf
      from public.pagamento p
     where p.reserva_id = p_reserva_id and p.estado = 'confirmado'
     order by p.confirmado_em desc nulls last, p.criado_em desc
     limit 1;

    insert into public.ajuste_cota (
      bolao_id, reserva_id, pagamento_id, tipo, valor_ct, estado,
      titular_origem_id, motivo, chave_fato
    )
    values (
      b.id, p_reserva_id, v_pag_conf.id, 'desistencia', v_devolucao_ct, 'pendente',
      v_part.id, nullif(pg_catalog.btrim(coalesce(p_motivo, '')), ''),
      'desistencia:' || p_reserva_id::text
    )
    on conflict (bolao_id, chave_fato) do nothing;
  end if;

  perform public.registrar_evento(
    b.id, 'desistencia_registrada', v_perfil,
    pg_catalog.jsonb_build_object('cotas', coalesce(v_qtd_cotas, 0))
  );

  perform interno.enfileirar_aviso(
    b.organizador_id,
    'desistencia_registrada',
    b.id,
    'reserva:' || p_reserva_id::text || ':desistencia',
    pg_catalog.jsonb_build_object('nome', v_part.nome_curto)
  );

  if v_liberou then
    perform interno.ofertar_vaga(b.id);
  end if;

  v_resultado := pg_catalog.jsonb_build_object(
    'reserva_id', p_reserva_id,
    'estado', 'desistente',
    'devolucao_pendente_ct', v_devolucao_ct
  );
  perform interno.gravar_resultado_comando(p_chave, v_escopo, v_resultado);
  return v_resultado;
end;
$$;

comment on function public.registrar_desistencia(uuid, text, text) is 'rpc:autenticado';

create function public.registrar_devolucao(
  p_ajuste_id uuid,
  p_valor_ct bigint,
  p_comprovante_id uuid default null,
  p_chave text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_ajuste public.ajuste_cota;
  b public.bolao;
  v_perfil uuid;
  v_escopo text;
  v_novo_devolvido bigint;
  v_saldo bigint;
  v_novo_estado text;
  v_numeros int[];
  v_cota record;
  v_n int;
  v_resultado jsonb;
begin
  select a.* into v_ajuste from public.ajuste_cota a where a.id = p_ajuste_id;
  if not found then
    perform interno.falhar('ajuste_inexistente');
  end if;

  b := public.travar_bolao(v_ajuste.bolao_id);
  perform public.exigir_papel(b.id, array['organizador']);
  v_perfil := interno.perfil_atual();
  -- Não chama interno.exigir_sem_suspensao: devolver dinheiro nunca fica bloqueado.

  if p_chave is null or pg_catalog.char_length(p_chave) not between 8 and 200 then
    perform interno.falhar('chave_invalida');
  end if;

  v_escopo := 'registrar_devolucao:' || b.id::text;
  if not public.executar_idempotente(
    p_chave, v_escopo,
    pg_catalog.jsonb_build_object(
      'ajuste_id', p_ajuste_id::text,
      'valor_ct', p_valor_ct,
      'comprovante_id', p_comprovante_id::text
    )
  ) then
    return interno.resultado_comando(p_chave, v_escopo);
  end if;

  select a.* into v_ajuste from public.ajuste_cota a where a.id = p_ajuste_id;

  if v_ajuste.estado in ('devolvido', 'cancelado', 'registrado') then
    perform interno.falhar('ajuste_ja_quitado');
  end if;

  if p_valor_ct is null or p_valor_ct <= 0 or (v_ajuste.valor_devolvido_ct + p_valor_ct) > v_ajuste.valor_ct then
    perform interno.falhar('valor_excede_devido');
  end if;

  v_novo_devolvido := v_ajuste.valor_devolvido_ct + p_valor_ct;
  v_saldo := v_ajuste.valor_ct - v_novo_devolvido;
  v_novo_estado := case when v_saldo = 0 then 'devolvido' else 'parcial' end;

  update public.ajuste_cota a
     set valor_devolvido_ct = v_novo_devolvido,
         estado = v_novo_estado,
         comprovante_id = coalesce(p_comprovante_id, a.comprovante_id)
   where a.id = p_ajuste_id
   returning * into v_ajuste;

  if v_novo_estado = 'devolvido' then
    if v_ajuste.tipo = 'desistencia' then
      -- Só as cotas que continuam de quem desistiu; a cota transferida segue paga com o novo titular.
      if v_ajuste.pagamento_id is not null then
        update public.pagamento_cota pc
           set ativo = false
         where pc.pagamento_id = v_ajuste.pagamento_id and pc.ativo
           and pc.cota_id in (
             select x.id from public.cota x
              where x.reserva_id = v_ajuste.reserva_id
                and x.titular_id = v_ajuste.titular_origem_id
           );
        update public.pagamento p
           set estado = case
                 when exists (select 1 from public.pagamento_cota pc
                               where pc.pagamento_id = p.id and pc.ativo) then 'devolvido_parcial'
                 else 'devolvido'
               end
         where p.id = v_ajuste.pagamento_id;
      end if;

      if v_ajuste.reserva_id is not null then
        select coalesce(pg_catalog.array_agg(x.numero order by x.numero), '{}'::int[])
          into v_numeros
          from public.cota x
         where x.reserva_id = v_ajuste.reserva_id
           and x.titular_id = v_ajuste.titular_origem_id;

        for v_cota in
          select x.id from public.cota x
           where x.reserva_id = v_ajuste.reserva_id
             and x.titular_id = v_ajuste.titular_origem_id
           order by x.numero
        loop
          perform interno.revogar_verificacao_cota(v_cota.id);
        end loop;

        update public.cota x
           set estado = 'livre',
               reserva_id = null,
               titular_id = null,
               nota_compartilhamento = null
         where x.reserva_id = v_ajuste.reserva_id
           and x.titular_id = v_ajuste.titular_origem_id;

        perform public.registrar_evento(
          b.id, 'cota_liberada', v_perfil,
          pg_catalog.jsonb_build_object('cotas', pg_catalog.to_jsonb(v_numeros))
        );
        perform interno.ofertar_vaga(b.id);
      end if;
    elsif v_ajuste.tipo = 'verificacao' then
      if v_ajuste.pagamento_id is not null then
        update public.pagamento p
           set estado = 'devolvido'
         where p.id = v_ajuste.pagamento_id;
      end if;
    end if;
  end if;

  select pg_catalog.count(*)::int + 1 into v_n
    from public.evento_auditoria e
   where e.bolao_id = b.id and e.tipo = 'devolucao_registrada';

  perform public.registrar_evento(
    b.id, 'devolucao_registrada', v_perfil,
    pg_catalog.jsonb_build_object('tipo', v_ajuste.tipo, 'valor_ct', p_valor_ct)
  );

  perform interno.enfileirar_aviso(
    v_ajuste.titular_origem_perfil_id,
    'devolucao_registrada',
    b.id,
    'ajuste:' || p_ajuste_id::text || ':devolucao:' || v_n::text,
    pg_catalog.jsonb_build_object('valor_ct', p_valor_ct)
  );

  v_resultado := pg_catalog.jsonb_build_object(
    'ajuste_id', p_ajuste_id,
    'estado', v_novo_estado,
    'valor_devolvido_ct', v_novo_devolvido,
    'saldo_ct', v_saldo
  );
  perform interno.gravar_resultado_comando(p_chave, v_escopo, v_resultado);
  return v_resultado;
end;
$$;

comment on function public.registrar_devolucao(uuid, bigint, uuid, text) is 'rpc:autenticado';

revoke execute on function
  public.registrar_desistencia(uuid, text, text),
  public.registrar_devolucao(uuid, bigint, uuid, text)
  from public, anon, authenticated;
grant execute on function
  public.registrar_desistencia(uuid, text, text),
  public.registrar_devolucao(uuid, bigint, uuid, text)
  to authenticated;
