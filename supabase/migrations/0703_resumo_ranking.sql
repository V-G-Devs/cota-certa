-- F07.3: resumo agregado das sugestões (ler_resumo_sugestoes) e contagem interna de votos
-- (interno.ranking_sugestoes) para o fechamento da F08. Respeita L-33 (sigilo) e L-34 (reembolso sai).

-- Contagem de votos por dezena (1 voto por participante pago não desistente, sem peso por cota).
-- Ordem de transporte: votos desc, dezena asc; o desempate real pela semente fica em ranking.ts/dart.
create function interno.ranking_sugestoes(p_bolao_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with elegiveis as (
    select s.participante_id, s.dezenas
      from public.sugestao s
     where s.bolao_id = p_bolao_id
       and not s.surpresinha
       and s.dezenas is not null
       and exists (
         select 1
           from public.cota c
           left join public.reserva r on r.id = c.reserva_id
          where c.bolao_id = p_bolao_id
            and c.titular_id = s.participante_id
            and c.estado = 'paga'
            and (r.id is null or r.estado <> 'desistente' or r.participante_id <> c.titular_id)
       )
  ),
  votos as (
    select t.d::int as dezena, pg_catalog.count(distinct e.participante_id)::int as votos
      from elegiveis e
      cross join lateral pg_catalog.unnest(e.dezenas) as t(d)
     group by t.d
  )
  select coalesce(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object('dezena', v.dezena, 'votos', v.votos)
      order by v.votos desc, v.dezena asc
    ),
    '[]'::jsonb
  )
  from votos v;
$$;

create function public.ler_resumo_sugestoes(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_perfil uuid;
  v_part_id uuid;
  v_tem_cota_paga boolean := false;
  v_pessoas int := 0;
  v_total_dezenas int := 0;
  v_minha jsonb := null;
  v_posso_sugerir boolean := false;
  v_res jsonb;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador', 'participante']);
  v_perfil := interno.perfil_atual();

  select x.* into b from public.bolao x where x.id = p_bolao_id;

  select pg_catalog.count(*)::int,
         coalesce(pg_catalog.sum(pg_catalog.array_length(s.dezenas, 1)), 0)::int
    into v_pessoas, v_total_dezenas
    from public.sugestao s
   where s.bolao_id = b.id
     and not s.surpresinha
     and s.dezenas is not null
     and exists (
       select 1
         from public.cota c
         left join public.reserva r on r.id = c.reserva_id
        where c.bolao_id = b.id
          and c.titular_id = s.participante_id
          and c.estado = 'paga'
          and (r.id is null or r.estado <> 'desistente' or r.participante_id <> c.titular_id)
     );

  select pa.id into v_part_id
    from public.participante pa
   where pa.bolao_id = b.id
     and pa.perfil_id = v_perfil;

  v_tem_cota_paga := v_part_id is not null and exists (
    select 1
      from public.cota c
      left join public.reserva r on r.id = c.reserva_id
     where c.bolao_id = b.id
       and c.titular_id = v_part_id
       and c.estado = 'paga'
       and (r.id is null or r.estado <> 'desistente' or r.participante_id <> c.titular_id)
  );

  if v_tem_cota_paga then
    select pg_catalog.jsonb_build_object(
             'dezenas', case when s.dezenas is null then null else pg_catalog.to_jsonb(s.dezenas) end,
             'surpresinha', s.surpresinha,
             'atualizada_em', s.atualizada_em
           )
      into v_minha
      from public.sugestao s
     where s.bolao_id = b.id
       and s.participante_id = v_part_id;
  end if;

  v_posso_sugerir := v_tem_cota_paga
    and b.estado = 'aberto'
    and b.fecha_em is not null
    and pg_catalog.now() < b.fecha_em
    and b.modo_numeros = 'sugestoes';

  v_res := pg_catalog.jsonb_build_object(
    'pessoas_que_sugeriram', v_pessoas,
    'total_dezenas', v_total_dezenas,
    'pode_alterar_ate', b.fecha_em,
    'modo', b.modo_numeros,
    'minha', v_minha,
    'posso_sugerir', v_posso_sugerir
  );

  if b.estado in ('fechado', 'montado', 'registrado', 'sorteado', 'rateado', 'encerrado') then
    v_res := v_res || pg_catalog.jsonb_build_object('ranking', interno.ranking_sugestoes(b.id));
  end if;

  return v_res;
end;
$$;

comment on function public.ler_resumo_sugestoes(uuid) is 'rpc:autenticado';

revoke execute on function interno.ranking_sugestoes(uuid) from public, anon, authenticated;
grant execute on function interno.ranking_sugestoes(uuid) to service_role;

revoke execute on function public.ler_resumo_sugestoes(uuid) from public, anon, authenticated;
grant execute on function public.ler_resumo_sugestoes(uuid) to authenticated;
