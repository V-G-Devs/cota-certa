-- F06.9: transferir_cota até o sorteio (D-13.30, reconciliação item 22).
-- Mantém número, valor e alocação; revoga e reemite token; ignora limite máximo por pessoa.

create function public.transferir_cota(
  p_cota_id uuid,
  p_novo_participante_id uuid,
  p_motivo text,
  p_chave text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_cota public.cota;
  b public.bolao;
  v_perfil uuid;
  v_escopo text;
  v_sorteio_previsto timestamptz;
  v_ant public.participante;
  v_novo public.participante;
  v_n int;
  v_ajuste_id uuid;
  v_resultado jsonb;
begin
  select x.* into v_cota from public.cota x where x.id = p_cota_id;
  if not found then
    perform interno.falhar('cota_inexistente');
  end if;

  b := public.travar_bolao(v_cota.bolao_id);
  perform public.exigir_papel(b.id, array['organizador']);
  v_perfil := interno.perfil_atual();
  perform interno.exigir_sem_suspensao(v_perfil, b.id);

  if p_chave is null or pg_catalog.char_length(p_chave) not between 8 and 200 then
    perform interno.falhar('chave_invalida');
  end if;

  v_escopo := 'transferir_cota:' || b.id::text;
  if not public.executar_idempotente(
    p_chave, v_escopo,
    pg_catalog.jsonb_build_object(
      'cota_id', p_cota_id::text,
      'novo_participante_id', p_novo_participante_id::text,
      'motivo', coalesce(p_motivo, '')
    )
  ) then
    return interno.resultado_comando(p_chave, v_escopo);
  end if;

  select x.* into v_cota from public.cota x where x.id = p_cota_id;

  select cn.sorteio_previsto_em into v_sorteio_previsto
    from public.concurso cn
   where cn.id = b.concurso_id;

  if b.estado not in ('aberto', 'fechado', 'montado', 'registrado')
     or (v_sorteio_previsto is not null and pg_catalog.now() >= v_sorteio_previsto) then
    perform interno.falhar('transferencia_encerrada');
  end if;

  if v_cota.estado <> 'paga' then
    perform interno.falhar('cota_nao_paga');
  end if;

  select pa.* into v_novo
    from public.participante pa
   where pa.id = p_novo_participante_id
     and pa.bolao_id = b.id
     and pa.status = 'ativo';
  if not found or v_novo.id = v_cota.titular_id then
    perform interno.falhar('novo_titular_invalido');
  end if;

  select pa.* into v_ant from public.participante pa where pa.id = v_cota.titular_id;

  update public.cota x
     set titular_id = p_novo_participante_id
   where x.id = v_cota.id;

  if v_novo.perfil_id is not null then
    insert into public.bolao_papel (bolao_id, perfil_id, papel, ativo)
    values (b.id, v_novo.perfil_id, 'participante', true)
    on conflict (bolao_id, perfil_id, papel) do update set ativo = true;
  end if;

  perform interno.revogar_verificacao_cota(v_cota.id);
  perform interno.emitir_verificacao_cota(v_cota.id, v_cota.reserva_id);

  select pg_catalog.count(*)::int + 1 into v_n
    from public.ajuste_cota a
   where a.bolao_id = b.id
     and a.cota_id = v_cota.id
     and a.tipo = 'transferencia';

  insert into public.ajuste_cota (
    bolao_id, reserva_id, cota_id, tipo, valor_ct, estado,
    titular_origem_id, titular_destino_id, motivo, chave_fato
  )
  values (
    b.id, v_cota.reserva_id, v_cota.id, 'transferencia', 0, 'registrado',
    v_cota.titular_id, p_novo_participante_id,
    nullif(pg_catalog.btrim(coalesce(p_motivo, '')), ''),
    'transferencia:' || v_cota.id::text || ':' || v_n::text
  )
  returning id into v_ajuste_id;

  perform public.registrar_evento(
    b.id, 'cota_transferida', v_perfil,
    pg_catalog.jsonb_build_object(
      'numero', v_cota.numero,
      'motivo', coalesce(nullif(pg_catalog.btrim(coalesce(p_motivo, '')), ''), '')
    )
  );

  perform interno.enfileirar_aviso(
    v_ant.perfil_id,
    'cota_transferida',
    b.id,
    'transferencia:' || v_ajuste_id::text,
    pg_catalog.jsonb_build_object('numero', v_cota.numero, 'novo_titular', v_novo.nome_curto)
  );
  perform interno.enfileirar_aviso(
    v_novo.perfil_id,
    'cota_transferida',
    b.id,
    'transferencia:' || v_ajuste_id::text,
    pg_catalog.jsonb_build_object('numero', v_cota.numero, 'novo_titular', v_novo.nome_curto)
  );

  v_resultado := pg_catalog.jsonb_build_object(
    'cota_id', v_cota.id,
    'numero', v_cota.numero,
    'titular_anterior_id', v_cota.titular_id,
    'titular_novo_id', p_novo_participante_id
  );
  perform interno.gravar_resultado_comando(p_chave, v_escopo, v_resultado);
  return v_resultado;
end;
$$;

comment on function public.transferir_cota(uuid, uuid, text, text) is 'rpc:autenticado';

revoke execute on function public.transferir_cota(uuid, uuid, text, text) from public, anon, authenticated;
grant execute on function public.transferir_cota(uuid, uuid, text, text) to authenticated;
