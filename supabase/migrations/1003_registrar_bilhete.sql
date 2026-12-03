-- F10.2: autorização de envio de evidência, classificação pelo horário do servidor e registro
-- transacional do bilhete com evento encadeado e aviso via F14.1.

create function interno.autorizar_evidencia(p_bolao_id uuid, p_ator uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_bolao public.bolao;
begin
  select b.* into v_bolao from public.bolao b where b.id = p_bolao_id;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;

  if p_ator is null or not exists (
    select 1
      from public.bolao_papel bp
     where bp.bolao_id = p_bolao_id
       and bp.perfil_id = p_ator
       and bp.ativo
       and bp.papel in ('organizador', 'coorganizador')
  ) then
    perform interno.falhar('sem_permissao');
  end if;

  if v_bolao.estado = 'cancelado' then
    perform interno.falhar('estado_invalido');
  end if;

  if v_bolao.estado not in ('montado', 'registrado', 'sorteado', 'rateado', 'encerrado')
     or not exists (
       select 1 from public.lista_jogos l
        where l.bolao_id = p_bolao_id and l.selada_em is not null
     ) then
    perform interno.falhar('lista_nao_selada');
  end if;
end;
$$;

create function interno.classificar_recebimento(p_bolao_id uuid, p_recebido_em timestamptz)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_bolao public.bolao;
  v_concurso public.concurso;
  v_config public.config_loteria;
  v_sorteio timestamptz;
  v_limite timestamptz;
begin
  select b.* into v_bolao from public.bolao b where b.id = p_bolao_id;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;

  select c.* into v_concurso from public.concurso c where c.id = v_bolao.concurso_id;
  v_config := public.config_vigente(p_bolao_id);

  -- apos_sorteio é testado primeiro (Global Constraints / D-15).
  v_sorteio := coalesce(v_concurso.sorteio_real_em, v_concurso.sorteio_previsto_em);
  if p_recebido_em >= v_sorteio then
    return 'apos_sorteio';
  end if;

  v_limite := interno.cfg_instante(v_config, 'limite_registro');
  if p_recebido_em <= v_limite then
    return 'no_prazo';
  end if;

  return 'apos_limite';
end;
$$;

create function interno.registrar_bilhete(
  p_bolao_id uuid,
  p_ator uuid,
  p_original jsonb,
  p_redigido jsonb,
  p_hash bytea,
  p_jogo_ids uuid[],
  p_origem text,
  p_substitui_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_bolao public.bolao;
  v_concurso public.concurso;
  v_lista_id uuid;
  v_existente public.bilhete;
  v_jogos_distintos uuid[];
  v_qtd_validos int;
  v_ordens int[];
  v_agora timestamptz;
  v_classificacao text;
  v_orig_id uuid;
  v_red_id uuid;
  v_orig_hash bytea;
  v_red_hash bytea;
  v_bilhete_id uuid;
  v_seq bigint;
  v_tipo_evento text;
  v_dados_evento jsonb;
  v_janela text;
  v_total_fotos bigint;
begin
  v_bolao := public.travar_bolao(p_bolao_id);
  perform interno.autorizar_evidencia(p_bolao_id, p_ator);

  if p_origem is not null and p_origem not in ('camera', 'galeria') then
    perform interno.falhar('campo_invalido', 'origem');
  end if;

  if p_hash is null or pg_catalog.octet_length(p_hash) <> 32 then
    perform interno.falhar('hash_invalido');
  end if;

  if p_jogo_ids is null or pg_catalog.cardinality(p_jogo_ids) = 0 then
    perform interno.falhar('jogo_fora_da_lista');
  end if;

  select l.id into v_lista_id
    from public.lista_jogos l
   where l.bolao_id = p_bolao_id and l.selada_em is not null;

  select pg_catalog.array_agg(distinct x)
    into v_jogos_distintos
    from pg_catalog.unnest(p_jogo_ids) as x
   where x is not null;

  if v_jogos_distintos is null or pg_catalog.cardinality(v_jogos_distintos) <> pg_catalog.cardinality(p_jogo_ids) then
    -- deduplicar apenas se não houver nulos; nulos são recusados
    if exists (select 1 from pg_catalog.unnest(p_jogo_ids) as x where x is null) then
      perform interno.falhar('jogo_fora_da_lista');
    end if;
  end if;

  select pg_catalog.count(*), pg_catalog.array_agg(j.ordem order by j.ordem)
    into v_qtd_validos, v_ordens
    from public.jogo j
    left join interno.registro_vigente rv on rv.jogo_id = j.id
   where j.lista_id = v_lista_id
     and j.id = any (v_jogos_distintos)
     and coalesce(rv.status, 'pendente') <> 'nao_registrado';

  if v_qtd_validos <> pg_catalog.cardinality(v_jogos_distintos) then
    perform interno.falhar('jogo_fora_da_lista');
  end if;

  if p_substitui_id is not null and not exists (
    select 1 from public.bilhete b
     where b.id = p_substitui_id and b.bolao_id = p_bolao_id
  ) then
    perform interno.falhar('campo_invalido', 'substitui_id');
  end if;

  -- Idempotência por (bolao_id, hash_original): devolve o existente sem novo evento nem aviso.
  select b.* into v_existente
    from public.bilhete b
   where b.bolao_id = p_bolao_id and b.hash_original = p_hash;

  if found then
    return pg_catalog.jsonb_build_object(
      'bilhete_id', v_existente.id,
      'recebido_em', interno.instante_utc(v_existente.recebido_em),
      'classificacao', v_existente.classificacao,
      'evento_seq', v_existente.evento_seq,
      'duplicado', true
    );
  end if;

  if p_original is null or pg_catalog.jsonb_typeof(p_original) <> 'object'
     or p_redigido is null or pg_catalog.jsonb_typeof(p_redigido) <> 'object' then
    perform interno.falhar('campo_invalido');
  end if;

  v_orig_id := (p_original ->> 'arquivo_id')::uuid;
  v_red_id := (p_redigido ->> 'arquivo_id')::uuid;
  v_orig_hash := pg_catalog.decode(p_original ->> 'hash_hex', 'hex');
  v_red_hash := pg_catalog.decode(p_redigido ->> 'hash_hex', 'hex');

  if v_orig_id is null or v_red_id is null
     or pg_catalog.octet_length(v_orig_hash) <> 32
     or pg_catalog.octet_length(v_red_hash) <> 32 then
    perform interno.falhar('campo_invalido');
  end if;

  v_agora := interno.agora();
  v_classificacao := interno.classificar_recebimento(p_bolao_id, v_agora);
  select c.* into v_concurso from public.concurso c where c.id = v_bolao.concurso_id;

  insert into public.arquivo (id, bolao_id, categoria, bucket, storage_key, mime, bytes, hash, criado_em, enviado_por)
  values (
    v_orig_id, p_bolao_id, 'bilhete_original',
    p_original ->> 'bucket', p_original ->> 'storage_key',
    p_original ->> 'mime', (p_original ->> 'bytes')::bigint,
    v_orig_hash, v_agora, p_ator
  );

  insert into public.arquivo (id, bolao_id, categoria, bucket, storage_key, mime, bytes, hash, criado_em, enviado_por)
  values (
    v_red_id, p_bolao_id, 'bilhete_publico',
    p_redigido ->> 'bucket', p_redigido ->> 'storage_key',
    p_redigido ->> 'mime', (p_redigido ->> 'bytes')::bigint,
    v_red_hash, v_agora, p_ator
  );

  v_bilhete_id := pg_catalog.gen_random_uuid();
  v_dados_evento := pg_catalog.jsonb_build_object(
    'bilhete_id', v_bilhete_id,
    'hash_hex', pg_catalog.encode(p_hash, 'hex'),
    'recebido_em', interno.instante_utc(v_agora),
    'classificacao', v_classificacao,
    'origem', p_origem,
    'jogos', v_ordens
  );

  if p_substitui_id is not null then
    v_tipo_evento := 'foto_substituida';
    v_dados_evento := v_dados_evento || pg_catalog.jsonb_build_object('substitui_id', p_substitui_id);
  else
    v_tipo_evento := 'foto_publicada';
  end if;

  v_seq := public.registrar_evento(p_bolao_id, v_tipo_evento, p_ator, v_dados_evento);

  insert into public.bilhete (
    id, bolao_id, arquivo_original_id, arquivo_redigido_id, hash_original,
    recebido_em, classificacao, origem_captura, enviado_por, substitui_id, evento_seq
  )
  values (
    v_bilhete_id, p_bolao_id, v_orig_id, v_red_id, p_hash,
    v_agora, v_classificacao, p_origem, p_ator, p_substitui_id, v_seq
  );

  insert into public.bilhete_jogo (bilhete_id, jogo_id, registro_versao)
  select v_bilhete_id, j.id, rv.versao
    from public.jogo j
    left join interno.registro_vigente rv on rv.jogo_id = j.id
   where j.id = any (v_jogos_distintos);

  select pg_catalog.count(*) into v_total_fotos
    from public.bilhete b
   where b.bolao_id = p_bolao_id;

  v_janela := pg_catalog.to_char(v_agora at time zone v_concurso.fuso, 'YYYYMMDDHH24');

  perform interno.enfileirar_aviso_membros(
    p_bolao_id,
    'fotos_publicadas',
    'bolao:' || p_bolao_id::text || ':fotos:' || v_janela,
    pg_catalog.jsonb_build_object('fotos', v_total_fotos)
  );

  return pg_catalog.jsonb_build_object(
    'bilhete_id', v_bilhete_id,
    'recebido_em', interno.instante_utc(v_agora),
    'classificacao', v_classificacao,
    'evento_seq', v_seq,
    'duplicado', false
  );
end;
$$;

revoke execute on function
  interno.autorizar_evidencia(uuid, uuid),
  interno.classificar_recebimento(uuid, timestamptz),
  interno.registrar_bilhete(uuid, uuid, jsonb, jsonb, bytea, uuid[], text, uuid)
  from public, anon, authenticated;

grant execute on function
  interno.autorizar_evidencia(uuid, uuid),
  interno.classificar_recebimento(uuid, timestamptz),
  interno.registrar_bilhete(uuid, uuid, jsonb, jsonb, bytea, uuid[], text, uuid)
  to service_role;
