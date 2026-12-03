-- F11 (revisão): a divergência API x manual (L-43) compara as dezenas, não o conteudo_hash.
-- O hash inclui as faixas: a Caixa publica as dezenas antes do rateio, então a busca grava uma versão
-- da API sem faixas e outra com faixas. Com a comparação por hash, confirmar qualquer uma delas (ou uma
-- manual com as mesmas dezenas e faixas preenchidas) caía em divergente e nunca virava oficial.

create or replace function interno.confirmar_resultado(
  p_resultado_id uuid,
  p_operador_id uuid,
  p_dezenas smallint[],
  p_faixas jsonb
)
returns public.resultado
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_res public.resultado;
  v_concurso public.concurso;
  v_faixas jsonb := coalesce(p_faixas, '{}'::jsonb);
  v_hash bytea;
  v_confirmacoes int;
begin
  perform interno.exigir_operador_resultado(p_operador_id);

  select r.* into v_res
    from public.resultado r
   where r.id = p_resultado_id;
  if not found then
    perform interno.falhar('resultado_inexistente');
  end if;

  select c.* into v_concurso
    from public.concurso c
   where c.id = v_res.concurso_id
   for update;

  select r.* into v_res
    from public.resultado r
   where r.id = p_resultado_id;

  if v_res.estado in ('substituido', 'retificado', 'oficial') then
    perform interno.falhar('versao_desatualizada');
  end if;

  perform interno.validar_faixas(v_faixas);

  if p_dezenas is null or pg_catalog.array_ndims(p_dezenas) <> 1 then
    perform interno.falhar('conteudo_diferente');
  end if;

  v_hash := interno.hash_resultado(v_concurso.numero, p_dezenas, v_faixas);
  if v_hash is distinct from v_res.conteudo_hash then
    perform interno.falhar('conteudo_diferente');
  end if;

  if exists (
    select 1
      from public.resultado_confirmacao rc
     where rc.resultado_id = p_resultado_id
       and rc.operador_id = p_operador_id
  ) then
    perform interno.falhar('operador_repetido');
  end if;

  insert into public.resultado_confirmacao (resultado_id, operador_id, conteudo_hash, vinculo)
  values (
    p_resultado_id,
    p_operador_id,
    v_hash,
    interno.vinculo_operador(p_operador_id, v_res.concurso_id)
  );

  select pg_catalog.count(*)::int
    into v_confirmacoes
    from public.resultado_confirmacao rc
   where rc.resultado_id = p_resultado_id;

  if v_confirmacoes >= 2 then
    -- Divergência API x manual sem motivo explícito mantém divergente e alerta a equipe (L-43).
    -- Compara as dezenas: as faixas da mesma apuração mudam quando a Caixa publica o rateio.
    if v_res.motivo_divergencia is null
       and exists (
         select 1
           from public.resultado r2
          where r2.concurso_id = v_res.concurso_id
            and r2.id <> v_res.id
            and r2.origem like 'api_%'
            and r2.estado <> 'substituido'
            and r2.dezenas <> v_res.dezenas
       ) then
      update public.resultado
         set estado = 'divergente'
       where id = v_res.id
      returning * into v_res;

      perform interno.alertar_equipe_resultado(v_res.concurso_id, 'api_manual_divergem');
    else
      update public.resultado
         set estado = 'retificado'
       where concurso_id = v_res.concurso_id
         and estado = 'oficial'
         and id <> v_res.id;

      update public.resultado
         set estado = 'oficial',
             confirmado_em = interno.agora()
       where id = v_res.id
      returning * into v_res;
    end if;
  end if;

  return v_res;
end;
$$;
