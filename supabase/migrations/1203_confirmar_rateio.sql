create function public.confirmar_rateio(p_bolao_id uuid, p_rateio_id uuid, p_chave text)
returns public.rateio
language plpgsql security definer
set search_path = ''
as $$
declare
  b public.bolao;
  r public.rateio;
  v_ator uuid;
  v_escopo text := 'confirmar_rateio:' || p_bolao_id::text;
  v_soma numeric;
  v_cotas bigint;
  v_participantes bigint;
  v_confirmado_em timestamptz := interno.agora();
begin
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  b := public.travar_bolao(p_bolao_id);
  v_ator := interno.perfil_atual();
  if b.registro_nao_declarado_em is not null then
    perform interno.falhar('registro_nao_declarado');
  end if;
  if not public.executar_idempotente(p_chave, v_escopo, pg_catalog.jsonb_build_object('rateio_id', p_rateio_id)) then
    select * into r from public.rateio where id = p_rateio_id and bolao_id = b.id and estado = 'confirmado';
    return r;
  end if;
  if b.estado <> 'sorteado' then
    perform interno.falhar('estado_invalido');
  end if;

  select * into r from public.rateio where id = p_rateio_id and bolao_id = b.id
    and estado = 'calculado' and metodo = 'liquido_informado';
  if not found then
    perform interno.falhar('rateio_nao_calculado');
  end if;
  if not exists (
    select 1 from public.resultado where id = r.resultado_id and concurso_id = b.concurso_id and estado = 'oficial'
  ) then
    perform interno.falhar('resultado_retificado');
  end if;
  select pg_catalog.sum(valor_ct), pg_catalog.count(*) into v_soma, v_cotas
    from public.premio_cota where rateio_id = r.id;
  if v_soma is distinct from r.recebido_ct or v_cotas = 0 then
    perform interno.falhar('rateio_inconsistente');
  end if;

  update public.rateio set estado = 'confirmado', confirmado_em = v_confirmado_em
    where id = r.id returning * into r;
  update public.bolao set estado = 'rateado' where id = b.id;
  insert into public.premio_participante (rateio_id, participante_id, valor_ct, estado)
  select r.id, titular_id, pg_catalog.sum(valor_ct)::bigint,
    case when pg_catalog.sum(valor_ct) = 0 then 'recebido' else 'a_pagar' end
  from public.premio_cota where rateio_id = r.id group by titular_id;
  get diagnostics v_participantes = row_count;

  perform public.registrar_evento(b.id, 'rateio_confirmado', v_ator, pg_catalog.jsonb_build_object(
    'recebido_ct', r.recebido_ct, 'diferenca_ct', r.diferenca_ct,
    'cotas', v_cotas, 'participantes', v_participantes
  ));
  perform interno.enfileirar_aviso(p.perfil_id, 'rateio_publicado', b.id, 'rateio:' || r.id || ':publicado')
  from public.premio_participante pp join public.participante p on p.id = pp.participante_id
  where pp.rateio_id = r.id and pp.valor_ct > 0 and p.perfil_id is not null;
  perform realtime.send('{"estado":"rateado"}'::jsonb, 'rateio', 'bolao:' || b.id, true);
  return r;
end;
$$;

comment on function public.confirmar_rateio(uuid, uuid, text) is 'rpc:autenticado';
revoke execute on function public.confirmar_rateio(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.confirmar_rateio(uuid, uuid, text) to authenticated;

