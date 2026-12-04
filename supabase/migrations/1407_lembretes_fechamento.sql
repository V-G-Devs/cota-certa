-- Horas locais por versão, congeladas com a configuração do bolão.
alter table public.config_loteria
  add column hora_lembrete_registro time not null default time '09:00',
  add column hora_aviso_dia_sorteio time not null default time '09:00';

create function interno.lembrar_conciliacao_acabando(p_agora timestamptz default now())
returns int
language sql security definer set search_path = ''
as $$
  select coalesce(pg_catalog.sum(interno.enfileirar_aviso_membros(
    b.id, 'conciliacao_acabando', 'bolao:' || b.id || ':conciliacao_acabando',
    pg_catalog.jsonb_build_object(
      'minutos', pg_catalog.floor(extract(epoch from b.conciliacao_ate - p_agora) / 60)::int,
      'pendentes', p.pendentes),
    array['organizador', 'coorganizador']
  )), 0)::int
    from public.bolao b
    cross join lateral (
      select pg_catalog.count(*) as pendentes
        from public.pagamento pg
        join public.reserva r on r.id = pg.reserva_id and r.bolao_id = pg.bolao_id
       where pg.bolao_id = b.id and pg.estado in ('aguardando', 'informado', 'divergente')
         and r.estado = 'ativa'
    ) p
   where b.estado = 'fechado' and p.pendentes > 0
     and b.conciliacao_ate > p_agora and b.conciliacao_ate <= p_agora + interval '30 minutes';
$$;

create function interno.lembrar_registro(p_agora timestamptz default now())
returns int
language sql security definer set search_path = ''
as $$
  select coalesce(pg_catalog.sum(interno.enfileirar_aviso_membros(
    b.id, 'lembrete_registro',
    'bolao:' || b.id || ':registro:' || pg_catalog.to_char(h.agora_local, 'YYYY-MM-DD'),
    '{}'::jsonb, array['organizador', 'coorganizador']
  )), 0)::int
    from public.bolao b
    join public.concurso c on c.id = b.concurso_id
    join public.config_loteria cfg on cfg.id = b.config_versao_id
    cross join lateral (
      select p_agora at time zone c.fuso as agora_local,
        (c.sorteio_previsto_em at time zone c.fuso)::date as dia_sorteio
    ) h
   where b.estado = 'montado'
     and h.agora_local::date between h.dia_sorteio - 3 and h.dia_sorteio
     and h.agora_local::time >= cfg.hora_lembrete_registro
     and h.agora_local::time - cfg.hora_lembrete_registro < interval '1 hour'
     and p_agora < least(c.encerra_apostas_em, c.sorteio_previsto_em, interno.cfg_instante(cfg, 'limite_registro'));
$$;

create function interno.avisar_dia_do_sorteio(p_agora timestamptz default now())
returns int
language sql security definer set search_path = ''
as $$
  select coalesce(pg_catalog.sum(interno.enfileirar_aviso_membros(
    b.id, 'dia_do_sorteio', 'bolao:' || b.id || ':dia_sorteio',
    pg_catalog.jsonb_build_object('jogos', interno.dados_alerta_registro(b.id, c.sorteio_previsto_em)->'registrados'),
    array['participante', 'organizador', 'coorganizador']
  )), 0)::int
    from public.bolao b
    join public.concurso c on c.id = b.concurso_id
    join public.config_loteria cfg on cfg.id = b.config_versao_id
    cross join lateral (select p_agora at time zone c.fuso as agora_local) h
   where b.estado = 'registrado' and p_agora < c.sorteio_previsto_em
     and h.agora_local::date = (c.sorteio_previsto_em at time zone c.fuso)::date
     and h.agora_local::time >= cfg.hora_aviso_dia_sorteio;
$$;

create function interno.executar_lembretes(p_agora timestamptz default now())
returns jsonb
language sql security definer set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'reserva_vencendo', interno.lembrar_reservas_vencendo(p_agora),
    'abertura_sem_reserva', interno.lembrar_abertura_sem_reserva(p_agora),
    'sugerir_dezenas', interno.lembrar_sugerir_dezenas(p_agora),
    'conciliacao_acabando', interno.lembrar_conciliacao_acabando(p_agora),
    'lembrete_registro', interno.lembrar_registro(p_agora),
    'dia_do_sorteio', interno.avisar_dia_do_sorteio(p_agora)
  );
$$;

-- A F09 mantém o alerta por hora. O texto acompanha o limite efetivo do registro.
update public.modelo_aviso
   set titulo = 'Registro pendente no {bolao}',
       corpo = '{orientacao_registro} Sem isso, o rateio fica bloqueado e todos verão "registro não declarado".'
 where tipo = 'registro_pendente';

create or replace function interno.alertar_registro_pendente()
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
  v_orientacao text;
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
      if v_agora < v_limite then
        v_orientacao := 'Registre os jogos ou declare os não registrados até '
          || pg_catalog.to_char(v_limite at time zone v_bolao.fuso, 'DD/MM "às" HH24:MI') || '.';
      elsif v_agora >= v_bolao.encerra_apostas_em then
        v_orientacao := 'As apostas já encerraram. Declare os jogos não registrados.';
      else
        v_orientacao := 'O prazo de registro terminou. Declare os jogos não registrados.';
      end if;
      perform public.registrar_evento(v_bolao.id, 'registro_pendente_avisado', null,
        pg_catalog.jsonb_build_object('destino', 'organizacao', 'hora', v_hora));
      if interno.enfileirar_aviso_membros(v_bolao.id, 'registro_pendente',
        'bolao:' || v_bolao.id || ':registro_pendente:' || v_hora,
        pg_catalog.jsonb_build_object('orientacao_registro', v_orientacao),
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

revoke all on function interno.lembrar_conciliacao_acabando(timestamptz),
  interno.lembrar_registro(timestamptz), interno.avisar_dia_do_sorteio(timestamptz),
  interno.executar_lembretes(timestamptz), interno.alertar_registro_pendente()
  from public, anon, authenticated, cota_equipe, service_role;
grant execute on function interno.lembrar_conciliacao_acabando(timestamptz),
  interno.lembrar_registro(timestamptz), interno.avisar_dia_do_sorteio(timestamptz),
  interno.executar_lembretes(timestamptz), interno.alertar_registro_pendente()
  to service_role;

select cron.schedule('lembretes', '*/5 * * * *', $$select interno.executar_lembretes()$$);
