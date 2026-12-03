-- F07.2: RPC salvar_sugestao (dezenas ordenadas ou surpresinha).
-- Valida cota paga não desistente, modo 'sugestoes', prazo pelo relógio do servidor e universo/base
-- da configuração congelada. Grava evento sugestao_salva anônimo (sem dezenas nem participante).

create function public.salvar_sugestao(
  p_bolao_id uuid,
  p_dezenas smallint[] default null,
  p_surpresinha boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  b public.bolao;
  v_cfg public.config_loteria;
  v_part_id uuid;
  v_surpresinha boolean := coalesce(p_surpresinha, false);
  v_dezenas smallint[];
  v_atualizada_em timestamptz;
begin
  b := public.travar_bolao(p_bolao_id);
  perform interno.exigir_sem_suspensao(v_perfil, b.id);

  select pa.id into v_part_id
    from public.participante pa
   where pa.bolao_id = b.id
     and pa.perfil_id = v_perfil
     and exists (
       select 1
         from public.cota c
         left join public.reserva r on r.id = c.reserva_id
        where c.bolao_id = b.id
          and c.titular_id = pa.id
          and c.estado = 'paga'
          and (r.id is null or r.estado <> 'desistente' or r.participante_id <> c.titular_id)
     );
  if v_part_id is null then
    perform interno.falhar('cota_nao_paga');
  end if;

  if b.modo_numeros is distinct from 'sugestoes' then
    perform interno.falhar('modo_sem_sugestoes');
  end if;

  if b.estado <> 'aberto' or b.fecha_em is null or pg_catalog.now() >= b.fecha_em then
    perform interno.falhar('sugestoes_encerradas');
  end if;

  v_cfg := public.config_vigente(b.id);

  if v_surpresinha then
    v_dezenas := null;
  else
    if p_dezenas is null
       or pg_catalog.array_ndims(p_dezenas) is distinct from 1
       or pg_catalog.array_length(p_dezenas, 1) not between 1 and v_cfg.base
       or exists (
         select 1
           from pg_catalog.unnest(p_dezenas) as t(d)
          where d is null or d < 1 or d > v_cfg.universo
       ) then
      perform interno.falhar('dezenas_invalidas');
    end if;

    select pg_catalog.array_agg(distinct t.d order by t.d)
      into v_dezenas
      from pg_catalog.unnest(p_dezenas) as t(d);

    if pg_catalog.array_length(v_dezenas, 1) <> pg_catalog.array_length(p_dezenas, 1) then
      perform interno.falhar('dezenas_invalidas');
    end if;
  end if;

  insert into public.sugestao (bolao_id, participante_id, dezenas, surpresinha, atualizada_em)
  values (b.id, v_part_id, v_dezenas, v_surpresinha, pg_catalog.now())
  on conflict (bolao_id, participante_id) do update
    set dezenas = excluded.dezenas,
        surpresinha = excluded.surpresinha,
        atualizada_em = excluded.atualizada_em
  returning atualizada_em into v_atualizada_em;

  -- Evento sem dezenas nem ator_ref para não vazar quem sugeriu quando (03 Etapa 6, L-33).
  perform public.registrar_evento(b.id, 'sugestao_salva', null, '{}'::jsonb);

  return pg_catalog.jsonb_build_object(
    'dezenas', case when v_dezenas is null then null else pg_catalog.to_jsonb(v_dezenas) end,
    'surpresinha', v_surpresinha,
    'atualizada_em', v_atualizada_em,
    'pode_alterar_ate', b.fecha_em
  );
end;
$$;

comment on function public.salvar_sugestao(uuid, smallint[], boolean) is 'rpc:autenticado';

revoke execute on function public.salvar_sugestao(uuid, smallint[], boolean) from public, anon, authenticated;
grant execute on function public.salvar_sugestao(uuid, smallint[], boolean) to authenticated;
