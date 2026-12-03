alter table public.arquivo drop constraint arquivo_categoria_check;
alter table public.arquivo add constraint arquivo_categoria_check check (categoria in (
  'bilhete_original', 'bilhete_publico', 'prova_registro', 'comprovante',
  'comprovante_resgate', 'comprovante_repasse'
));

-- Até associar uma prova de repasse a um destinatário, só seu organizador a vê.
alter policy arquivo_membro on public.arquivo using (
  case
    when categoria = 'bilhete_original' then
      interno.tem_papel(bolao_id, array['organizador', 'coorganizador'])
    when categoria = 'comprovante_repasse' then interno.tem_papel(bolao_id, array['organizador'])
    when categoria = 'comprovante' then
      interno.tem_papel(bolao_id, array['organizador'])
      or enviado_por = (select p.id from public.perfil p where p.auth_id = (select auth.uid()))
    else interno.tem_papel(bolao_id, array['organizador', 'coorganizador', 'participante'])
  end
);

create function interno.contagens_premio(p_bolao_id uuid, p_resultado_id uuid)
returns jsonb
language sql stable
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'sena', coalesce(pg_catalog.sum((cj.contagens ->> 'sena')::bigint), 0),
    'quina', coalesce(pg_catalog.sum((cj.contagens ->> 'quina')::bigint), 0),
    'quadra', coalesce(pg_catalog.sum((cj.contagens ->> 'quadra')::bigint), 0)
  )
  from public.conferencia_jogo cj
  where cj.bolao_id = p_bolao_id and cj.resultado_id = p_resultado_id and cj.vale_para_premio;
$$;

create function interno.cotas_do_rateio(p_fechamento_id uuid)
returns jsonb
language sql stable
set search_path = ''
as $$
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'cota_id', c.id, 'numero', ce.numero, 'peso', ce.peso, 'titular_id', c.titular_id
  ) order by ce.numero), '[]'::jsonb)
  from public.cota_elegivel ce
  join public.cota c on c.id = ce.cota_id
  where ce.fechamento_id = p_fechamento_id and c.titular_id is not null
    and c.estado = 'paga'
    and not exists (
      select 1 from public.ajuste_cota a where a.bolao_id = c.bolao_id
        and a.cota_id = c.id and a.tipo = 'desistencia' and a.estado = 'devolvido'
    );
$$;

create function interno.ler_entrada_rateio(p_bolao_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  b public.bolao;
  r public.resultado;
  v_fechamento uuid;
begin
  select * into b from public.bolao where id = p_bolao_id;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;
  if b.registro_nao_declarado_em is not null then
    perform interno.falhar('registro_nao_declarado');
  end if;
  if b.estado <> 'sorteado' then
    perform interno.falhar('estado_invalido');
  end if;

  select * into r from public.resultado
  where concurso_id = b.concurso_id and estado = 'oficial';
  if not exists (
    select 1 from public.resultado_aplicacao a
    where a.bolao_id = b.id and a.resultado_id = r.id and a.estado = 'oficial'
  ) then
    perform interno.falhar('resultado_nao_oficial');
  end if;
  select l.fechamento_id into v_fechamento from public.lista_jogos l
    where l.bolao_id = b.id and l.selada_em is not null;

  return pg_catalog.jsonb_build_object(
    'bolao_id', b.id, 'resultado_id', r.id, 'fechamento_id', v_fechamento,
    'aliquota_ir_bp', (public.config_vigente(b.id)).aliquota_ir_bp,
    'faixas', r.faixas, 'contagens', interno.contagens_premio(b.id, r.id),
    'cotas', interno.cotas_do_rateio(v_fechamento)
  );
end;
$$;

create function interno.calcular_rateio(
  p_bolao_id uuid, p_resultado_id uuid, p_metodo text, p_calculo jsonb,
  p_ator_id uuid default null
)
returns public.rateio
language plpgsql security definer
set search_path = ''
as $$
declare
  b public.bolao := public.travar_bolao(p_bolao_id);
  v_entrada jsonb;
  v_cotas jsonb;
  v_estado text;
  v_est public.rateio;
  v_rateio public.rateio;
  v_bruto bigint;
  v_ir bigint;
  v_liquido bigint;
  v_recebido bigint;
  v_diferenca bigint;
  v_incompleta boolean;
  v_prova uuid;
  v_justificativa text;
  v_total bigint;
  v_parcelas jsonb := p_calculo -> 'parcelas';
  v_esperadas jsonb;
begin
  if p_metodo is null or p_metodo not in ('estimativa', 'liquido_informado') then
    perform interno.falhar('metodo_invalido');
  end if;
  if p_metodo = 'liquido_informado' and p_ator_id is distinct from b.organizador_id then
    perform interno.falhar('sem_permissao');
  end if;
  v_entrada := interno.ler_entrada_rateio(b.id);
  if p_resultado_id is distinct from (v_entrada ->> 'resultado_id')::uuid then
    perform interno.falhar('resultado_nao_oficial');
  end if;
  v_cotas := v_entrada -> 'cotas';
  if v_cotas = '[]'::jsonb then
    perform interno.falhar('sem_cotas_elegiveis');
  end if;

  if p_metodo = 'estimativa' then
    v_estado := 'estimado';
    v_bruto := (p_calculo ->> 'bruto_ct')::bigint;
    v_ir := (p_calculo ->> 'ir_ct')::bigint;
    v_liquido := (p_calculo ->> 'liquido_est_ct')::bigint;
    v_incompleta := coalesce((p_calculo ->> 'estimativa_incompleta')::boolean, false);
    if (v_incompleta and (v_bruto is not null or v_ir is not null or v_liquido is not null))
      or (not v_incompleta and (
        v_bruto is null or v_ir is null or v_liquido is null
        or v_bruto - v_ir <> v_liquido
      )) then
      perform interno.falhar('rateio_inconsistente');
    end if;
    v_total := v_liquido;
  else
    v_estado := 'calculado';
    v_recebido := (p_calculo ->> 'recebido_ct')::bigint;
    if v_recebido is null or v_recebido < 0 then
      perform interno.falhar('total_invalido');
    end if;
    v_prova := (p_calculo ->> 'comprovante_id')::uuid;
    if not exists (
      select 1 from public.arquivo a where a.id = v_prova and a.bolao_id = b.id
        and a.categoria = 'comprovante_resgate' and a.enviado_por = b.organizador_id
    ) then
      perform interno.falhar('comprovante_obrigatorio');
    end if;
    select * into v_est from public.rateio
    where bolao_id = b.id and resultado_id = p_resultado_id and estado = 'estimado'
    order by versao desc limit 1;
    v_bruto := v_est.bruto_ct;
    v_ir := v_est.ir_ct;
    v_liquido := v_est.liquido_est_ct;
    v_incompleta := coalesce(v_est.estimativa_incompleta, true);
    v_diferenca := v_recebido - v_liquido;
    v_justificativa := nullif(pg_catalog.btrim(p_calculo ->> 'justificativa'), '');
    if v_diferenca <> 0 and v_justificativa is null then
      perform interno.falhar('justificativa_obrigatoria');
    end if;
    v_total := v_recebido;
  end if;

  v_esperadas := '[]'::jsonb;
  if v_total is not null then
    select pg_catalog.jsonb_agg(pg_catalog.to_jsonb(r) order by r.ordem_resto)
      into v_esperadas from interno.ratear_maior_resto_sql(v_total, v_cotas) r;
  end if;
  if v_parcelas is null or pg_catalog.jsonb_typeof(v_parcelas) <> 'array' then
    perform interno.falhar('rateio_inconsistente');
  end if;
  if v_esperadas is distinct from (
    select coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) order by x.ordem_resto), '[]'::jsonb)
    from pg_catalog.jsonb_to_recordset(v_parcelas) x(cota_id uuid, valor_ct bigint, ordem_resto int)
  ) then
    perform interno.falhar('rateio_inconsistente');
  end if;

  if v_estado = 'estimado' then
    select * into v_rateio from public.rateio
      where bolao_id = b.id and estado = v_estado and resultado_id = p_resultado_id
        and (bruto_ct, ir_ct, liquido_est_ct, estimativa_incompleta)
          is not distinct from (v_bruto, v_ir, v_liquido, v_incompleta);
    if found then
      return v_rateio;
    end if;
  end if;
  update public.rateio set estado = 'substituido' where bolao_id = b.id and estado = v_estado;
  insert into public.rateio (
    bolao_id, resultado_id, fechamento_id, versao, estado, metodo, bruto_ct, ir_ct,
    liquido_est_ct, recebido_ct, diferenca_ct, justificativa, comprovante_id, estimativa_incompleta
  )
  values (
    b.id, p_resultado_id, (v_entrada ->> 'fechamento_id')::uuid,
    (select coalesce(pg_catalog.max(versao), 0) + 1 from public.rateio where bolao_id = b.id),
    v_estado, p_metodo, v_bruto, v_ir, v_liquido, v_recebido, v_diferenca,
    v_justificativa, v_prova, v_incompleta
  ) returning * into v_rateio;
  insert into public.premio_cota (rateio_id, cota_id, cota_numero, titular_id, valor_ct, ordem_resto)
  select v_rateio.id, r.cota_id, c.numero, c.titular_id, r.valor_ct, r.ordem_resto
  from pg_catalog.jsonb_to_recordset(v_esperadas) r(cota_id uuid, valor_ct bigint, ordem_resto int)
  join pg_catalog.jsonb_to_recordset(v_cotas) c(cota_id uuid, numero int, titular_id uuid)
    using (cota_id);

  perform public.registrar_evento(b.id, 'rateio_calculado', p_ator_id, pg_catalog.jsonb_build_object(
    'metodo', p_metodo, 'recebido_ct', v_recebido, 'diferenca_ct', v_diferenca
  ));
  return v_rateio;
end;
$$;

revoke execute on function interno.contagens_premio(uuid, uuid), interno.cotas_do_rateio(uuid),
  interno.ler_entrada_rateio(uuid), interno.calcular_rateio(uuid, uuid, text, jsonb, uuid)
  from public, anon, authenticated;
grant execute on function interno.ler_entrada_rateio(uuid), interno.calcular_rateio(uuid, uuid, text, jsonb, uuid)
  to service_role;

