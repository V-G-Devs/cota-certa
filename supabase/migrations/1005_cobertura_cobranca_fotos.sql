-- F10.6: cobertura de fotos (ler_cobertura_fotos), cobrança pelo participante/co-organizador
-- (cobrar_fotos_organizador) e aviso automático de fotos faltantes (avisar_fotos_faltantes + pg_cron).

create function interno.jogos_sem_foto(p_bolao_id uuid)
returns int[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(pg_catalog.array_agg(j.ordem order by j.ordem), '{}'::int[])
    from public.lista_jogos l
    join public.jogo j on j.lista_id = l.id
    left join interno.registro_vigente rv on rv.jogo_id = j.id
   where l.bolao_id = p_bolao_id
     and l.selada_em is not null
     and coalesce(rv.status, 'pendente') <> 'nao_registrado'
     and not exists (
       select 1 from public.bilhete_jogo bj where bj.jogo_id = j.id
     );
$$;

create function public.ler_cobertura_fotos(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_perfil uuid;
  v_bolao public.bolao;
  v_concurso public.concurso;
  v_config public.config_loteria;
  v_lista public.lista_jogos;
  v_eh_gestor boolean;
  v_eh_cobrador boolean;
  v_sem_foto int[];
  v_jogos_total int;
  v_jogos_json jsonb;
  v_fotos_json jsonb;
  v_agora timestamptz := interno.agora();
  v_janela text;
  v_ja_cobrou boolean;
  v_pode_enviar boolean;
  v_pode_cobrar boolean;
  v_limite timestamptz;
  v_sorteio timestamptz;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador', 'participante']);
  v_perfil := interno.perfil_atual();

  select l.* into v_lista
    from public.lista_jogos l
   where l.bolao_id = p_bolao_id and l.selada_em is not null;
  if not found then
    perform interno.falhar('lista_nao_selada');
  end if;

  select b.* into v_bolao from public.bolao b where b.id = p_bolao_id;
  select c.* into v_concurso from public.concurso c where c.id = v_bolao.concurso_id;
  v_config := public.config_vigente(p_bolao_id);

  v_limite := interno.cfg_instante(v_config, 'limite_registro');
  v_sorteio := coalesce(v_concurso.sorteio_real_em, v_concurso.sorteio_previsto_em);

  v_eh_gestor := interno.tem_papel(p_bolao_id, array['organizador', 'coorganizador']);
  v_sem_foto := interno.jogos_sem_foto(p_bolao_id);

  select pg_catalog.count(*)::int,
         coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
           'jogo_id', j.id,
           'ordem', j.ordem,
           'coberto', exists (select 1 from public.bilhete_jogo bj where bj.jogo_id = j.id)
         ) order by j.ordem), '[]'::jsonb)
    into v_jogos_total, v_jogos_json
    from public.jogo j
    left join interno.registro_vigente rv on rv.jogo_id = j.id
   where j.lista_id = v_lista.id
     and coalesce(rv.status, 'pendente') <> 'nao_registrado';

  v_pode_enviar := v_eh_gestor
    and v_bolao.estado in ('montado', 'registrado', 'sorteado', 'rateado', 'encerrado');

  v_eh_cobrador := interno.tem_papel(p_bolao_id, array['coorganizador'])
    or exists (
      select 1
        from public.cota_elegivel ce
        join public.participante p on p.id = ce.titular_id
       where ce.fechamento_id = v_lista.fechamento_id
         and p.perfil_id = v_perfil
    );

  v_janela := pg_catalog.to_char(v_agora at time zone v_concurso.fuso, 'YYYYMMDDHH24');
  v_ja_cobrou := exists (
    select 1
      from public.comando_idempotente ci
     where ci.ator_ref = v_perfil
       and ci.escopo = 'cobrar_fotos'
       and ci.chave = 'fotos:' || p_bolao_id::text || ':' || v_perfil::text || ':' || v_janela
  );

  v_pode_cobrar := v_eh_cobrador
    and v_bolao.estado in ('montado', 'registrado')
    and pg_catalog.cardinality(v_sem_foto) > 0
    and not v_ja_cobrou;

  select coalesce(pg_catalog.jsonb_agg((
           pg_catalog.jsonb_build_object(
             'bilhete_id', b.id,
             'recebido_em', interno.instante_utc(b.recebido_em),
             'classificacao', b.classificacao,
             'origem', b.origem_captura,
             'jogos', coalesce((
               select pg_catalog.array_agg(j.ordem order by j.ordem)
                 from public.bilhete_jogo bj
                 join public.jogo j on j.id = bj.jogo_id
                where bj.bilhete_id = b.id
             ), '{}'::int[]),
             'caminho_publico', ar.storage_key,
             'hash_hex', pg_catalog.encode(b.hash_original, 'hex'),
             'carimbo', coalesce(ct_dir.estado, ct_seq.estado, 'pendente')
           ) || case
                  when v_eh_gestor then pg_catalog.jsonb_build_object('caminho_original', ao.storage_key)
                  else '{}'::jsonb
                end
         ) order by b.recebido_em desc, b.evento_seq desc), '[]'::jsonb)
    into v_fotos_json
    from public.bilhete b
    join public.arquivo ar on ar.id = b.arquivo_redigido_id
    join public.arquivo ao on ao.id = b.arquivo_original_id
    left join public.carimbo_tempo ct_dir on ct_dir.id = b.carimbo_id
    left join public.carimbo_tempo ct_seq on ct_seq.bolao_id = b.bolao_id and ct_seq.seq = b.evento_seq
   where b.bolao_id = p_bolao_id;

  return pg_catalog.jsonb_build_object(
    'jogos_total', v_jogos_total,
    'jogos_cobertos', v_jogos_total - pg_catalog.cardinality(v_sem_foto),
    'jogos_sem_foto', v_sem_foto,
    'limite_registro', interno.instante_utc(v_limite),
    'sorteio_previsto_em', interno.instante_utc(v_sorteio),
    'pode_enviar', v_pode_enviar,
    'pode_cobrar', v_pode_cobrar,
    'jogos', v_jogos_json,
    'fotos', v_fotos_json
  );
end;
$$;

create function public.cobrar_fotos_organizador(p_bolao_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_bolao public.bolao;
  v_concurso public.concurso;
  v_fech_id uuid;
  v_sem_foto int[];
  v_agora timestamptz := interno.agora();
  v_janela text;
  v_proxima_em timestamptz;
  v_chave text;
begin
  v_bolao := public.travar_bolao(p_bolao_id);

  select f.id into v_fech_id from public.fechamento f where f.bolao_id = p_bolao_id;

  if not (
    interno.tem_papel(p_bolao_id, array['coorganizador'])
    or (v_fech_id is not null and exists (
      select 1
        from public.cota_elegivel ce
        join public.participante p on p.id = ce.titular_id
       where ce.fechamento_id = v_fech_id
         and p.perfil_id = v_perfil
    ))
  ) then
    perform interno.falhar('sem_permissao');
  end if;

  perform interno.exigir_sem_suspensao(v_perfil, p_bolao_id);

  if v_bolao.estado not in ('montado', 'registrado') then
    perform interno.falhar('estado_invalido');
  end if;

  v_sem_foto := interno.jogos_sem_foto(p_bolao_id);
  if pg_catalog.cardinality(v_sem_foto) = 0 then
    perform interno.falhar('fotos_completas');
  end if;

  select c.* into v_concurso from public.concurso c where c.id = v_bolao.concurso_id;
  v_janela := pg_catalog.to_char(v_agora at time zone v_concurso.fuso, 'YYYYMMDDHH24');
  v_proxima_em := (pg_catalog.date_trunc('hour', v_agora at time zone v_concurso.fuso) + interval '1 hour')
    at time zone v_concurso.fuso;
  v_chave := 'fotos:' || p_bolao_id::text || ':' || v_perfil::text || ':' || v_janela;

  if not public.executar_idempotente(v_chave, 'cobrar_fotos') then
    return pg_catalog.jsonb_build_object(
      'cobrado', false,
      'proxima_em', interno.instante_utc(v_proxima_em)
    );
  end if;

  -- Evento sem p_ator para não expor quem cobrou (D-13.15).
  perform public.registrar_evento(
    p_bolao_id,
    'fotos_cobradas',
    null,
    pg_catalog.jsonb_build_object('jogos_sem_foto', v_sem_foto)
  );

  perform interno.enfileirar_aviso_membros(
    p_bolao_id,
    'fotos_cobradas',
    'bolao:' || p_bolao_id::text || ':fotos:' || v_janela,
    pg_catalog.jsonb_build_object('sorteio_previsto_em', interno.instante_utc(v_concurso.sorteio_previsto_em)),
    array['organizador', 'coorganizador'],
    array[v_perfil]
  );

  return pg_catalog.jsonb_build_object(
    'cobrado', true,
    'proxima_em', interno.instante_utc(v_proxima_em)
  );
end;
$$;

create function interno.avisar_fotos_faltantes()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_agora timestamptz := interno.agora();
  v_bolao record;
  v_config public.config_loteria;
  v_sem_foto int[];
  v_janela text;
  v_ja_avisou_antes boolean;
  v_destino text;
  v_papeis text[];
  v_avisados int := 0;
begin
  for v_bolao in
    select b.id, c.fuso, c.sorteio_previsto_em, c.sorteio_real_em
      from public.bolao b
      join public.concurso c on c.id = b.concurso_id
     where b.estado in ('montado', 'registrado')
       and exists (
         select 1 from public.lista_jogos l
          where l.bolao_id = b.id and l.selada_em is not null
       )
     order by b.id
     for update of b skip locked
  loop
    v_config := public.config_vigente(v_bolao.id);
    if v_agora < interno.cfg_instante(v_config, 'aviso_registro_desde')
       or v_agora >= coalesce(v_bolao.sorteio_real_em, v_bolao.sorteio_previsto_em) then
      continue;
    end if;

    v_sem_foto := interno.jogos_sem_foto(v_bolao.id);
    if pg_catalog.cardinality(v_sem_foto) = 0 then
      continue;
    end if;

    v_janela := pg_catalog.to_char(v_agora at time zone v_bolao.fuso, 'YYYYMMDDHH24');
    if exists (
      select 1
        from public.evento_auditoria e
       where e.bolao_id = v_bolao.id
         and e.tipo = 'fotos_faltantes_avisado'
         and e.dados_publicaveis ->> 'janela' = v_janela
    ) then
      continue;
    end if;

    v_ja_avisou_antes := exists (
      select 1
        from public.evento_auditoria e
       where e.bolao_id = v_bolao.id
         and e.tipo = 'fotos_faltantes_avisado'
    );

    if v_ja_avisou_antes then
      v_destino := 'coorganizador';
      v_papeis := array['organizador', 'coorganizador'];
    else
      v_destino := 'organizador';
      v_papeis := array['organizador'];
    end if;

    perform public.registrar_evento(
      v_bolao.id,
      'fotos_faltantes_avisado',
      null,
      pg_catalog.jsonb_build_object(
        'destino', v_destino,
        'janela', v_janela,
        'jogos_sem_foto', v_sem_foto
      )
    );

    perform interno.enfileirar_aviso_membros(
      v_bolao.id,
      'fotos_cobradas',
      'bolao:' || v_bolao.id::text || ':fotos:' || v_janela,
      pg_catalog.jsonb_build_object('sorteio_previsto_em', interno.instante_utc(v_bolao.sorteio_previsto_em)),
      v_papeis
    );

    v_avisados := v_avisados + 1;
  end loop;

  return v_avisados;
end;
$$;

comment on function public.ler_cobertura_fotos(uuid) is 'rpc:autenticado';
comment on function public.cobrar_fotos_organizador(uuid) is 'rpc:autenticado';

revoke execute on function
  interno.jogos_sem_foto(uuid),
  interno.avisar_fotos_faltantes(),
  public.ler_cobertura_fotos(uuid),
  public.cobrar_fotos_organizador(uuid)
  from public, anon, authenticated;

grant execute on function
  public.ler_cobertura_fotos(uuid),
  public.cobrar_fotos_organizador(uuid)
  to authenticated;

grant execute on function
  interno.jogos_sem_foto(uuid),
  interno.avisar_fotos_faltantes()
  to service_role;

select cron.schedule('avisar_fotos_faltantes', '* * * * *', 'select interno.avisar_fotos_faltantes()');
