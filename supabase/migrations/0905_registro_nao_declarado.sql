-- F09.5: avisos agendados, ocorrência e sinalização de registro não declarado.
create function interno.dados_alerta_registro(p_bolao_id uuid, p_sorteio timestamptz)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'sorteio_previsto_em', interno.instante_utc(p_sorteio),
    'registrados', pg_catalog.count(*) filter (where r.status in ('registrado', 'corrigido')),
    'total_jogos', pg_catalog.count(*))
  from public.lista_jogos l
  join public.jogo j on j.lista_id = l.id
  left join interno.registro_vigente r on r.jogo_id = j.id
  where l.bolao_id = p_bolao_id and l.selada_em is not null;
$$;

create function interno.marcar_registro_nao_declarado(p_bolao_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao := public.travar_bolao(p_bolao_id);
  v_sorteio timestamptz;
  v_dados jsonb;
begin
  if b.estado <> 'montado' or b.registro_nao_declarado_em is not null then
    return false;
  end if;
  select c.sorteio_previsto_em into v_sorteio from public.concurso c where c.id = b.concurso_id;
  if interno.agora() < v_sorteio
     or exists (select 1 from public.evento_auditoria e where e.bolao_id = p_bolao_id and e.tipo = 'registro_concluido')
     or exists (
       select 1 from public.lista_jogos l
       join public.jogo j on j.lista_id = l.id
       join public.registro_jogo r on r.jogo_id = j.id
       where l.bolao_id = p_bolao_id and l.selada_em is not null and r.status = 'nao_registrado'
     ) then
    return false;
  end if;

  v_dados := interno.dados_alerta_registro(p_bolao_id, v_sorteio);
  update public.bolao set registro_nao_declarado_em = v_sorteio where id = p_bolao_id;
  perform public.registrar_evento(p_bolao_id, 'registro_nao_declarado', null, v_dados);
  perform interno.abrir_ocorrencia_sistema(p_bolao_id, 'registro_nao_declarado', 'critica', v_dados);
  return true;
end;
$$;

create function interno.alertar_registro_pendente()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_agora timestamptz := interno.agora();
  v_bolao record;
  v_config public.config_loteria;
  v_hora text;
  v_limite timestamptz;
  v_ocorrencia uuid;
  v_boloes_avisados int := 0;
begin
  for v_bolao in
    select b.id, c.fuso, c.sorteio_previsto_em, c.encerra_apostas_em
      from public.bolao b
      join public.concurso c on c.id = b.concurso_id
     where b.estado = 'montado' and b.registro_nao_declarado_em is null
     order by b.id
     for update of b skip locked
  loop
    if v_agora >= v_bolao.sorteio_previsto_em then
      perform interno.marcar_registro_nao_declarado(v_bolao.id);
      continue;
    end if;

    v_config := public.config_vigente(v_bolao.id);
    v_hora := pg_catalog.to_char(v_agora at time zone v_bolao.fuso, 'YYYY-MM-DD"T"HH24');
    if v_agora >= interno.cfg_instante(v_config, 'aviso_registro_desde')
       and not exists (
         select 1 from public.evento_auditoria e
         where e.bolao_id = v_bolao.id and e.tipo = 'registro_pendente_avisado'
           and e.dados_publicaveis @> pg_catalog.jsonb_build_object('destino', 'organizacao', 'hora', v_hora)
       ) then
      v_limite := least(interno.cfg_instante(v_config, 'limite_registro'), v_bolao.encerra_apostas_em);
      perform public.registrar_evento(v_bolao.id, 'registro_pendente_avisado', null,
        pg_catalog.jsonb_build_object('destino', 'organizacao', 'hora', v_hora));
      if interno.enfileirar_aviso_membros(v_bolao.id, 'registro_pendente',
        'bolao:' || v_bolao.id || ':registro_pendente:' || v_hora,
        pg_catalog.jsonb_build_object('limite_registro', interno.instante_utc(v_limite)),
        array['organizador','coorganizador']) > 0 then
        v_boloes_avisados := v_boloes_avisados + 1;
      end if;
    end if;

    if v_agora >= interno.cfg_instante(v_config, 'alerta_equipe_registro')
       and not exists (
         select 1 from public.evento_auditoria e
         where e.bolao_id = v_bolao.id and e.tipo = 'registro_pendente_avisado'
           and e.dados_publicaveis->>'destino' = 'equipe'
       ) then
      v_ocorrencia := interno.abrir_ocorrencia_sistema(v_bolao.id, 'alerta_montado', 'alta',
        interno.dados_alerta_registro(v_bolao.id, v_bolao.sorteio_previsto_em));
      perform public.registrar_evento(v_bolao.id, 'registro_pendente_avisado', null,
        pg_catalog.jsonb_build_object('destino', 'equipe', 'ocorrencia_id', v_ocorrencia));
    end if;
  end loop;
  return v_boloes_avisados;
end;
$$;

create function interno.exigir_registro_declarado(p_bolao_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if exists (
    select 1 from public.bolao b where b.id = p_bolao_id and b.registro_nao_declarado_em is not null
  ) then
    perform interno.falhar('registro_nao_declarado');
  end if;
end;
$$;

revoke execute on function
  interno.dados_alerta_registro(uuid, timestamptz),
  interno.marcar_registro_nao_declarado(uuid),
  interno.alertar_registro_pendente(),
  interno.exigir_registro_declarado(uuid)
  from public, anon, authenticated;

select cron.schedule('alertar_registro', '* * * * *', 'select interno.alertar_registro_pendente()');
