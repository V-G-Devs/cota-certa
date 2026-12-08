-- PGX-407: o sorteio da Virada 2026 é em 01/01/2027, mas o registro na lotérica continua acabando
-- em 31/12. A janela do lembrete (três dias antes até o dia) passa a contar do limite efetivo do
-- registro, e não do dia do sorteio. create or replace mantém os grants da 1407.
create or replace function interno.lembrar_registro(p_agora timestamptz default now())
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
      select least(c.encerra_apostas_em, c.sorteio_previsto_em,
                   interno.cfg_instante(cfg, 'limite_registro')) as limite
    ) l
    cross join lateral (
      select p_agora at time zone c.fuso as agora_local,
        (l.limite at time zone c.fuso)::date as dia_limite
    ) h
   where b.estado = 'montado'
     and h.agora_local::date between h.dia_limite - 3 and h.dia_limite
     and h.agora_local::time >= cfg.hora_lembrete_registro
     and h.agora_local::time - cfg.hora_lembrete_registro < interval '1 hour'
     and p_agora < l.limite;
$$;
