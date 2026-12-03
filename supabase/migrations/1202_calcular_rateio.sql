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
  if v_entrada -> 'contagens' = '{"sena":0,"quina":0,"quadra":0}'::jsonb then
    perform interno.falhar('sem_premio');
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
    if found then
      v_bruto := v_est.bruto_ct;
      v_ir := v_est.ir_ct;
      v_liquido := v_est.liquido_est_ct;
      v_incompleta := v_est.estimativa_incompleta;
    else
      -- A Edge já calculou a estimativa oficial, mesmo antes do primeiro ciclo do cron.
      v_bruto := (p_calculo ->> 'bruto_ct')::bigint;
      v_ir := (p_calculo ->> 'ir_ct')::bigint;
      v_liquido := (p_calculo ->> 'liquido_est_ct')::bigint;
      v_incompleta := v_liquido is null;
    end if;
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

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
select b, b, false, 15728640, array['image/jpeg', 'image/png', 'image/webp', 'application/pdf']
from (values ('comprovantes-resgate'), ('comprovantes-repasse')) buckets(b)
on conflict (id) do nothing;

-- A leitura do objeto segue a política da linha de arquivo, inclusive para o comprovante
-- do repasse depois que ele é associado ao destinatário.
create policy comprovantes_premio_leitura on storage.objects
  for select to authenticated using (
    bucket_id in ('comprovantes-resgate', 'comprovantes-repasse')
    and exists (
      select 1 from public.arquivo a where a.bucket = bucket_id and a.storage_key = name
    )
  );

create function interno.autorizar_comprovante_premio(
  p_bolao_id uuid, p_ator uuid, p_categoria text
)
returns void
language plpgsql stable security definer
set search_path = ''
as $$
declare
  b public.bolao;
begin
  select * into b from public.bolao where id = p_bolao_id;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;
  if p_ator is distinct from b.organizador_id then
    perform interno.falhar('sem_permissao');
  end if;
  if (p_categoria = 'comprovante_resgate' and b.estado = 'sorteado')
    or (p_categoria = 'comprovante_repasse' and b.estado = 'rateado') then
    return;
  end if;
  perform interno.falhar('estado_invalido');
end;
$$;

create function interno.registrar_comprovante_premio(
  p_id uuid, p_bolao_id uuid, p_categoria text, p_bucket text, p_key text,
  p_mime text, p_bytes bigint, p_hash bytea, p_ator uuid
)
returns void
language plpgsql security definer
set search_path = ''
as $$
begin
  perform public.travar_bolao(p_bolao_id);
  perform interno.autorizar_comprovante_premio(p_bolao_id, p_ator, p_categoria);
  if p_bucket is distinct from (case p_categoria when 'comprovante_resgate' then 'comprovantes-resgate'
      else 'comprovantes-repasse' end)
    or p_key is distinct from (p_bolao_id::text || '/' || p_id::text || case p_mime
        when 'image/jpeg' then '.jpg' when 'image/png' then '.png'
        when 'image/webp' then '.webp' when 'application/pdf' then '.pdf' end)
    or not exists (select 1 from storage.objects o where o.bucket_id = p_bucket and o.name = p_key)
  then
    perform interno.falhar('comprovante_obrigatorio');
  end if;
  insert into public.arquivo (id, bolao_id, categoria, bucket, storage_key, mime, bytes, hash, enviado_por)
  values (p_id, p_bolao_id, p_categoria, p_bucket, p_key, p_mime, p_bytes, p_hash, p_ator)
  on conflict (id) do nothing;
  if not exists (
    select 1 from public.arquivo a where a.id = p_id and a.bolao_id = p_bolao_id
      and a.categoria = p_categoria and a.bucket = p_bucket and a.storage_key = p_key
      and a.hash = p_hash and a.enviado_por = p_ator
  ) then
    perform interno.falhar('comprovante_obrigatorio');
  end if;
end;
$$;

revoke execute on function interno.autorizar_comprovante_premio(uuid, uuid, text),
  interno.registrar_comprovante_premio(uuid, uuid, text, text, text, text, bigint, bytea, uuid)
  from public, anon, authenticated;
grant execute on function interno.autorizar_comprovante_premio(uuid, uuid, text),
  interno.registrar_comprovante_premio(uuid, uuid, text, text, text, text, bigint, bytea, uuid)
  to service_role;
