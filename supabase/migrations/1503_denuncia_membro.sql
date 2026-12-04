-- Denúncias de membros ficam na fila privada e na trilha da equipe.
create function public.abrir_ocorrencia(p_bolao_id uuid, p_tipo text, p_relato text, p_chave text)
returns table(protocolo text, estado text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_autor uuid;
  v_relato text := pg_catalog.btrim(p_relato);
  v_escopo constant text := 'abrir_ocorrencia';
  v_resultado jsonb;
  v_limites jsonb;
  v_hora bigint;
  v_dia bigint;
  v_agora timestamptz;
  v_ocorrencia public.ocorrencia;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador','coorganizador','participante']);
  v_autor := interno.perfil_atual();
  if p_tipo is null or p_tipo <> all (array[
    'denuncia_troca_pix', 'denuncia_organizador', 'denuncia_pagamento', 'denuncia_premio', 'denuncia_outro'
  ]) then
    perform interno.falhar('tipo_invalido');
  end if;
  if coalesce(pg_catalog.char_length(v_relato), 0) < 10 then
    perform interno.falhar('relato_curto');
  end if;
  if pg_catalog.char_length(v_relato) > 2000 then
    perform interno.falhar('relato_longo');
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('denuncia:' || v_autor::text));
  if not public.executar_idempotente(p_chave, v_escopo,
    pg_catalog.jsonb_build_object('bolao_id', p_bolao_id, 'tipo', p_tipo, 'relato', v_relato)) then
    v_resultado := interno.resultado_comando(p_chave, v_escopo);
    return query select v_resultado ->> 'protocolo', v_resultado ->> 'estado';
    return;
  end if;

  v_agora := pg_catalog.clock_timestamp();
  v_limites := (public.config_vigente(p_bolao_id)).limites_canal -> 'ocorrencia';
  select count(*) filter (where o.criada_em > v_agora - interval '1 hour'), count(*)
    into v_hora, v_dia
    from public.ocorrencia o
   where o.autor_id = v_autor and o.origem = 'membro'
     and o.criada_em > v_agora - interval '24 hours';
  if v_hora >= coalesce((v_limites ->> 'por_hora')::int, 5)
    or v_dia >= coalesce((v_limites ->> 'por_dia')::int, 20) then
    perform interno.falhar('limite_denuncias');
  end if;

  loop
    insert into public.ocorrencia as o (protocolo, autor_id, bolao_id, origem, tipo, criada_em, atualizada_em)
    values (public.gerar_protocolo(), v_autor, p_bolao_id, 'membro', p_tipo, v_agora, v_agora)
    on conflict on constraint ocorrencia_protocolo_key do nothing
    returning o.* into v_ocorrencia;
    exit when found;
  end loop;
  insert into public.ocorrencia_privado (ocorrencia_id, relato) values (v_ocorrencia.id, v_relato);
  perform interno.registrar_auditoria_equipe(null, 'membro', 'denuncia_recebida',
    'ocorrencia', v_ocorrencia.id, null, 'ok');
  perform interno.gravar_resultado_comando(p_chave, v_escopo,
    pg_catalog.jsonb_build_object('protocolo', v_ocorrencia.protocolo, 'estado', v_ocorrencia.estado));
  return query select v_ocorrencia.protocolo, v_ocorrencia.estado;
end;
$$;

create function interno.protocolos_membro(p_bolao_id uuid, p_protocolo text)
returns table(protocolo text, tipo text, estado_publico text, criada_em timestamptz, atualizada_em timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select o.protocolo, o.tipo,
         case o.estado when 'recebida' then 'Recebida'
           when 'em_triagem' then 'Em análise'
           when 'em_analise' then 'Em análise'
           else 'Concluída'
         end,
         o.criada_em, o.atualizada_em
    from public.ocorrencia o
   where o.origem = 'membro' and o.autor_id = interno.perfil_atual()
     and (p_bolao_id is null or o.bolao_id = p_bolao_id)
     and (p_protocolo is null or o.protocolo = p_protocolo)
   order by o.criada_em desc, o.protocolo;
$$;

create function public.ler_protocolo(p_protocolo text)
returns table(protocolo text, tipo text, estado_publico text, criada_em timestamptz, atualizada_em timestamptz)
language sql
stable
strict
security definer
set search_path = ''
as $$
  select * from interno.protocolos_membro(null, p_protocolo);
$$;

create function public.listar_meus_protocolos(p_bolao_id uuid)
returns table(protocolo text, tipo text, estado_publico text, criada_em timestamptz, atualizada_em timestamptz)
language sql
stable
strict
security definer
set search_path = ''
as $$
  select * from interno.protocolos_membro(p_bolao_id, null);
$$;

comment on function public.abrir_ocorrencia(uuid, text, text, text) is 'rpc:autenticado';
comment on function public.ler_protocolo(text) is 'rpc:autenticado';
comment on function public.listar_meus_protocolos(uuid) is 'rpc:autenticado';

revoke execute on function interno.protocolos_membro(uuid, text)
  from public, anon, authenticated, service_role;
revoke execute on function public.abrir_ocorrencia(uuid, text, text, text),
  public.ler_protocolo(text), public.listar_meus_protocolos(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.abrir_ocorrencia(uuid, text, text, text),
  public.ler_protocolo(text), public.listar_meus_protocolos(uuid) to authenticated;
