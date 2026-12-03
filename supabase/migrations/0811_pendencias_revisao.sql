-- F08 (revisão, segunda rodada): pendências deixadas em aberto no PR #14.

-- 1) O prazo das sugestões usa o relógio do servidor `interno.agora()`, o mesmo do fechamento.
--    Antes era now(): o job fechava pelo interno.agora() e a sugestão aceitava pelo now().
create or replace function public.ler_resumo_sugestoes(p_bolao_id uuid)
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
        where c.bolao_id = b.id
          and c.titular_id = s.participante_id
          and interno.cota_vale_no_jogo(c)
     );

  select pa.id into v_part_id
    from public.participante pa
   where pa.bolao_id = b.id
     and pa.perfil_id = v_perfil;

  v_tem_cota_paga := v_part_id is not null and exists (
    select 1
      from public.cota c
     where c.bolao_id = b.id
       and c.titular_id = v_part_id
       and interno.cota_vale_no_jogo(c)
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
    and interno.agora() < b.fecha_em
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

create or replace function public.salvar_sugestao(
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
        where c.bolao_id = b.id
          and c.titular_id = pa.id
          and interno.cota_vale_no_jogo(c)
     );
  if v_part_id is null then
    perform interno.falhar('cota_nao_paga');
  end if;

  if b.modo_numeros is distinct from 'sugestoes' then
    perform interno.falhar('modo_sem_sugestoes');
  end if;

  if b.estado <> 'aberto' or b.fecha_em is null or interno.agora() >= b.fecha_em then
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
