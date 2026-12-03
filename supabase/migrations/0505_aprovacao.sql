-- F05.6: aprovação de entrada e novo código de convite. Só o organizador configura, lista, decide e
-- troca o código (D-13.22); só ele vê o telefone dos pedidos (D-14.3). Link novo invalida só o código
-- antigo; as reservas continuam (L-22). O modelo de aviso entrada_decidida fica em 1490_modelo_aviso_f05.sql
-- (modelo_aviso nasce em 1401, que roda depois desta migração).

create function public.configurar_aprovacao(p_bolao_id uuid, p_exige boolean)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare b public.bolao;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  b := public.travar_bolao(p_bolao_id);
  if b.estado not in ('rascunho', 'aberto') then
    perform interno.falhar('estado_invalido', b.estado);
  end if;
  if p_exige is null then
    perform interno.falhar('campo_invalido', 'exige_aprovacao');
  end if;
  if b.exige_aprovacao is distinct from p_exige then
    update public.bolao x set exige_aprovacao = p_exige where x.id = p_bolao_id;
    perform public.registrar_evento(p_bolao_id, 'aprovacao_configurada', interno.perfil_atual(),
      pg_catalog.jsonb_build_object('exige', p_exige));
  end if;
  return p_exige;
end;
$$;

comment on function public.configurar_aprovacao(uuid, boolean) is 'rpc:autenticado';

-- Pedidos abertos, do mais antigo ao mais novo. Nome completo e telefone: só o organizador.
create function public.listar_pedidos_entrada(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  return coalesce((
    select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
             'fila_id', f.id, 'nome', coalesce(pp.nome_completo, pa.nome_curto), 'telefone', u.phone,
             'quantidade', f.quantidade, 'pedido_em', f.entrou_em) order by f.entrou_em, f.id::text)
      from public.fila_entrada f
      join public.participante pa on pa.id = f.participante_id
      left join public.participante_privado pp on pp.participante_id = pa.id
      left join public.perfil pe on pe.id = pa.perfil_id
      left join auth.users u on u.id = pe.auth_id
     where f.bolao_id = p_bolao_id and f.motivo = 'aprovacao' and f.estado = 'aguardando'), '[]'::jsonb);
end;
$$;

comment on function public.listar_pedidos_entrada(uuid) is 'rpc:autenticado';

create function public.decidir_entrada(p_fila_id uuid, p_aprovar boolean, p_motivo text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  f public.fila_entrada;
  v_estado text;
  v_perfil uuid;
begin
  select x.* into f from public.fila_entrada x where x.id = p_fila_id and x.motivo = 'aprovacao';
  if not found then
    perform interno.falhar('pedido_inexistente');
  end if;
  perform public.exigir_papel(f.bolao_id, array['organizador']);
  perform public.travar_bolao(f.bolao_id);
  select x.* into f from public.fila_entrada x where x.id = p_fila_id;
  if f.estado <> 'aguardando' then
    perform interno.falhar('pedido_ja_decidido', f.estado);
  end if;
  if p_aprovar is null then
    perform interno.falhar('campo_invalido', 'aprovar');
  end if;
  v_estado := case when p_aprovar then 'aprovada' else 'recusada' end;
  update public.fila_entrada x
     set estado = v_estado, decidido_em = pg_catalog.now(),
         motivo_decisao = pg_catalog.left(nullif(pg_catalog.btrim(coalesce(p_motivo, '')), ''), 200)
   where x.id = f.id;
  update public.participante pa
     set status = case when p_aprovar then 'ativo' else 'recusado' end
   where pa.id = f.participante_id and pa.status = 'pendente_aprovacao';
  perform public.registrar_evento(f.bolao_id, case when p_aprovar then 'entrada_aprovada' else 'entrada_recusada' end,
    interno.perfil_atual(), pg_catalog.jsonb_build_object('fila_id', f.id));
  select pa.perfil_id into v_perfil from public.participante pa where pa.id = f.participante_id;
  perform interno.enfileirar_aviso(v_perfil, 'entrada_decidida', f.bolao_id, 'fila:' || f.id::text || ':decidida',
    pg_catalog.jsonb_build_object('resultado', v_estado));
  return pg_catalog.jsonb_build_object('estado', v_estado);
end;
$$;

comment on function public.decidir_entrada(uuid, boolean, text) is 'rpc:autenticado';

create function public.rotacionar_convite(p_bolao_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_codigo text;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  b := public.travar_bolao(p_bolao_id);
  if b.estado = 'cancelado' then
    perform interno.falhar('estado_invalido', b.estado);
  end if;
  update public.convite c set revogado_em = pg_catalog.now()
   where c.bolao_id = p_bolao_id and c.finalidade = 'participacao' and c.revogado_em is null;
  v_codigo := interno.gerar_codigo_convite(b.nome);
  insert into public.convite (bolao_id, codigo, finalidade) values (p_bolao_id, v_codigo, 'participacao');
  perform public.registrar_evento(p_bolao_id, 'link_regenerado', interno.perfil_atual(), '{}'::jsonb);
  return pg_catalog.jsonb_build_object('codigo', v_codigo);
end;
$$;

comment on function public.rotacionar_convite(uuid) is 'rpc:autenticado';

revoke execute on function public.configurar_aprovacao(uuid, boolean), public.listar_pedidos_entrada(uuid),
  public.decidir_entrada(uuid, boolean, text), public.rotacionar_convite(uuid) from public, anon, authenticated;
grant execute on function public.configurar_aprovacao(uuid, boolean), public.listar_pedidos_entrada(uuid),
  public.decidir_entrada(uuid, boolean, text), public.rotacionar_convite(uuid) to authenticated;
