-- F06.7: alterar_recebedor_pix (só até o fechamento, D-13.24, sem pausa, D-13.27)
-- e confirmar_aviso_pix (ciência do alerta D06).

create function public.alterar_recebedor_pix(
  p_bolao_id uuid,
  p_tipo text,
  p_chave text,
  p_nome_recebedor text,
  p_motivo text,
  p_chave_comando text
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
  v_entrada jsonb;
  v_chave_norm text;
  v_mascara text;
  v_nome_rec text;
  v_motivo text;
  v_atual public.chave_pix_historico;
  v_prox_versao int;
  v_agora timestamptz := pg_catalog.clock_timestamp();
  v_nova_id uuid;
  v_resultado jsonb;
begin
  b := public.travar_bolao(p_bolao_id);
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  v_perfil := interno.perfil_atual();
  perform interno.exigir_sem_suspensao(v_perfil, p_bolao_id);

  if p_chave_comando is null or pg_catalog.char_length(p_chave_comando) not between 8 and 200 then
    perform interno.falhar('chave_invalida');
  end if;

  v_escopo := 'alterar_recebedor_pix:' || p_bolao_id::text;
  v_entrada := pg_catalog.jsonb_build_object(
    'tipo', coalesce(p_tipo, ''),
    'chave_hash', pg_catalog.encode(extensions.digest(pg_catalog.convert_to(coalesce(p_chave, ''), 'UTF8'), 'sha256'), 'hex'),
    'nome_recebedor', coalesce(p_nome_recebedor, ''),
    'motivo', coalesce(p_motivo, '')
  );
  if not public.executar_idempotente(p_chave_comando, v_escopo, v_entrada) then
    return interno.resultado_comando(p_chave_comando, v_escopo);
  end if;

  -- Rascunho troca pela edição da F04; depois do fechamento, bloqueado (D-13.24).
  if b.estado = 'rascunho' then
    perform interno.falhar('estado_invalido');
  end if;
  if b.estado <> 'aberto' or pg_catalog.now() >= b.fecha_em then
    perform interno.falhar('chave_pix_bloqueada_apos_fechamento');
  end if;

  v_chave_norm := interno.normalizar_chave_pix(p_tipo, p_chave);
  v_mascara := public.mascarar_chave_pix(p_tipo, v_chave_norm);

  v_nome_rec := pg_catalog.regexp_replace(pg_catalog.btrim(coalesce(p_nome_recebedor, '')), '\s+', ' ', 'g');
  if pg_catalog.char_length(v_nome_rec) not between 2 and 60 then
    perform interno.falhar('nome_recebedor_invalido');
  end if;

  v_motivo := pg_catalog.btrim(coalesce(p_motivo, ''));
  if v_motivo = '' then
    perform interno.falhar('motivo_obrigatorio');
  end if;

  select k.* into v_atual
    from public.chave_pix_historico k
   where k.bolao_id = p_bolao_id
     and k.vigente_desde is not null
     and k.vigente_ate is null
   order by k.versao desc
   limit 1;

  select coalesce(pg_catalog.max(k.versao), 0) + 1 into v_prox_versao
    from public.chave_pix_historico k
   where k.bolao_id = p_bolao_id;

  update public.chave_pix_historico k
     set vigente_ate = v_agora
   where k.bolao_id = p_bolao_id
     and k.vigente_desde is not null
     and k.vigente_ate is null;

  insert into public.chave_pix_historico (
    bolao_id, versao, tipo, chave_cifrada, mascara, nome_recebedor,
    vigente_desde, motivo
  )
  values (
    p_bolao_id, v_prox_versao, p_tipo, interno.cifrar_chave_pix(v_chave_norm),
    v_mascara, v_nome_rec, v_agora, v_motivo
  )
  returning id into v_nova_id;

  perform public.registrar_evento(
    p_bolao_id, 'chave_pix_alterada', v_perfil,
    pg_catalog.jsonb_build_object(
      'versao', v_prox_versao,
      'mascara_anterior', v_atual.mascara,
      'mascara_nova', v_mascara
    )
  );

  perform interno.enfileirar_aviso_membros(
    p_bolao_id,
    'chave_pix_alterada',
    'chave:' || v_nova_id::text
  );

  v_resultado := pg_catalog.jsonb_build_object(
    'versao_id', v_nova_id,
    'versao', v_prox_versao,
    'mascara', v_mascara
  );
  perform interno.gravar_resultado_comando(p_chave_comando, v_escopo, v_resultado);
  return v_resultado;
end;
$$;

comment on function public.alterar_recebedor_pix(uuid, text, text, text, text, text) is 'rpc:autenticado';

create function public.confirmar_aviso_pix(
  p_bolao_id uuid,
  p_versao_chave_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_part_id uuid;
begin
  select pa.id into v_part_id
    from public.participante pa
   where pa.bolao_id = p_bolao_id and pa.perfil_id = v_perfil;
  if v_part_id is null then
    perform interno.falhar('sem_permissao');
  end if;

  if not exists (
    select 1 from public.chave_pix_historico k
     where k.id = p_versao_chave_id and k.bolao_id = p_bolao_id
  ) then
    perform interno.falhar('versao_chave_inexistente');
  end if;

  insert into public.ciencia_chave_pix (participante_id, chave_versao_id)
  values (v_part_id, p_versao_chave_id)
  on conflict (participante_id, chave_versao_id) do nothing;
end;
$$;

comment on function public.confirmar_aviso_pix(uuid, uuid) is 'rpc:autenticado';

revoke execute on function
  public.alterar_recebedor_pix(uuid, text, text, text, text, text),
  public.confirmar_aviso_pix(uuid, uuid)
  from public, anon, authenticated;
grant execute on function
  public.alterar_recebedor_pix(uuid, text, text, text, text, text),
  public.confirmar_aviso_pix(uuid, uuid)
  to authenticated;
