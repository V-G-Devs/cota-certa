-- Prazos por versão, congelados com as demais regras do bolão.
alter table public.config_loteria
  add column lembrete_convite_apos interval not null default interval '24 hours'
    check (lembrete_convite_apos > interval '0'),
  add column lembrete_sugestao_antes interval not null default interval '24 hours'
    check (lembrete_sugestao_antes > interval '0');

update public.modelo_aviso
   set titulo = 'Sua reserva vence em breve'
 where tipo = 'reserva_vencendo';

create function interno.lembrar_reservas_vencendo(p_agora timestamptz default now())
returns int
language sql security definer set search_path = ''
as $$
  select count(interno.enfileirar_aviso(
    p.perfil_id, 'reserva_vencendo', b.id, 'reserva:' || r.id || ':vencendo',
    pg_catalog.jsonb_build_object('reserva_id', r.id), p_agora
  ))::int
    from public.reserva r
    join public.bolao b on b.id = r.bolao_id
    join public.config_loteria cfg on cfg.id = b.config_versao_id
    join public.participante p on p.id = r.participante_id
   where b.estado = 'aberto' and b.fecha_em > p_agora
     and p.perfil_id is not null and p.status = 'ativo' and r.estado = 'ativa'
     and r.expira_em > p_agora and r.expira_em <= p_agora + interno.cfg_intervalo(cfg, 'lembrete_reserva_antes')
     and not exists (
       select from public.pagamento pg where pg.reserva_id = r.id
         and pg.estado in ('informado', 'divergente', 'confirmado')
     );
$$;

create function interno.lembrar_abertura_sem_reserva(p_agora timestamptz default now())
returns int
language sql security definer set search_path = ''
as $$
  select count(interno.enfileirar_aviso(
    p.perfil_id, 'abertura_sem_reserva', b.id, 'participante:' || p.id || ':sem_reserva',
    pg_catalog.jsonb_build_object('fecha_em', b.fecha_em, 'codigo', c.codigo), p_agora
  ))::int
    from public.participante p
    join public.bolao b on b.id = p.bolao_id
    join public.config_loteria cfg on cfg.id = b.config_versao_id
    cross join lateral (
      select codigo from public.convite
       where bolao_id = b.id and finalidade = 'participacao' and revogado_em is null
         and (expira_em is null or expira_em > p_agora)
       order by criado_em desc, id
       limit 1
    ) c
   where b.estado = 'aberto' and b.fecha_em > p_agora
     and p.perfil_id is not null and p.status = 'ativo'
     and p.criado_em <= p_agora - cfg.lembrete_convite_apos
     and not exists (select from public.reserva r where r.participante_id = p.id);
$$;

create function interno.lembrar_sugerir_dezenas(p_agora timestamptz default now())
returns int
language sql security definer set search_path = ''
as $$
  select count(interno.enfileirar_aviso(
    p.perfil_id, 'sugerir_dezenas', b.id, 'bolao:' || b.id || ':sugerir',
    pg_catalog.jsonb_build_object('fecha_em', b.fecha_em), p_agora
  ))::int
    from public.participante p
    join public.bolao b on b.id = p.bolao_id
    join public.config_loteria cfg on cfg.id = b.config_versao_id
   where b.estado = 'aberto' and b.modo_numeros = 'sugestoes'
     and b.fecha_em > p_agora and b.fecha_em <= p_agora + cfg.lembrete_sugestao_antes
     and p.perfil_id is not null and p.status = 'ativo'
     and exists (select from public.cota c where c.titular_id = p.id and c.bolao_id = b.id and c.estado = 'paga')
     and not exists (select from public.sugestao s where s.participante_id = p.id and s.bolao_id = b.id);
$$;

revoke all on function interno.lembrar_reservas_vencendo(timestamptz),
  interno.lembrar_abertura_sem_reserva(timestamptz), interno.lembrar_sugerir_dezenas(timestamptz)
  from public, anon, authenticated, service_role;
grant execute on function interno.lembrar_reservas_vencendo(timestamptz),
  interno.lembrar_abertura_sem_reserva(timestamptz), interno.lembrar_sugerir_dezenas(timestamptz)
  to service_role;
