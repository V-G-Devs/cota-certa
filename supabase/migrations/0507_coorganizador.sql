-- F05.8: co-organizador mínimo, um por bolão (D-13.7, D-13.22). Convite por token de 16 caracteres
-- (≈80 bits) que vale 7 dias e é de uso único. O co-organizador lê o painel; as RPCs que mudam o
-- bolão aceitam só o organizador; ele não vê telefone (D-14.3).

-- O token de co-organização tem 16 caracteres; o código de participação segue com 4 a 12 (gerar_codigo_convite).
alter table public.convite drop constraint convite_codigo_check;
alter table public.convite add constraint convite_codigo_check check (codigo ~ '^[A-Z0-9]{4,16}$');

create function interno.gerar_token_coorganizacao()
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  c_alfabeto constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  v_bytes bytea;
  v_token text;
begin
  loop
    v_bytes := extensions.gen_random_bytes(16);
    v_token := '';
    for i in 0..15 loop
      v_token := v_token || pg_catalog.substr(c_alfabeto, (pg_catalog.get_byte(v_bytes, i) % 32) + 1, 1);
    end loop;
    exit when not exists (select 1 from public.convite c where c.codigo = v_token);
  end loop;
  return v_token;
end;
$$;

create function public.convidar_coorganizador(p_bolao_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_token text;
  v_expira timestamptz := pg_catalog.now() + interval '7 days';
begin
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  perform public.travar_bolao(p_bolao_id);
  if exists (select 1 from public.bolao_papel bp where bp.bolao_id = p_bolao_id and bp.papel = 'coorganizador' and bp.ativo) then
    perform interno.falhar('coorganizador_ja_definido');
  end if;
  update public.convite c set revogado_em = pg_catalog.now()
   where c.bolao_id = p_bolao_id and c.finalidade = 'coorganizacao' and c.revogado_em is null;
  v_token := interno.gerar_token_coorganizacao();
  insert into public.convite (bolao_id, codigo, finalidade, expira_em) values (p_bolao_id, v_token, 'coorganizacao', v_expira);
  perform public.registrar_evento(p_bolao_id, 'coorganizacao_convidada', interno.perfil_atual(), '{}'::jsonb);
  return pg_catalog.jsonb_build_object('token', v_token, 'expira_em', v_expira);
end;
$$;

comment on function public.convidar_coorganizador(uuid) is 'rpc:autenticado';

create function public.aceitar_coorganizacao(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_conv public.convite;
  b public.bolao;
begin
  perform interno.exigir_conta_apta(v_perfil);
  select c.* into v_conv from public.convite c
   where c.codigo = interno.normalizar_codigo(p_token) and c.finalidade = 'coorganizacao';
  if not found then
    perform interno.falhar('convite_coorganizacao_invalido');
  end if;
  b := public.travar_bolao(v_conv.bolao_id);
  select c.* into v_conv from public.convite c where c.id = v_conv.id;
  if v_conv.revogado_em is not null or v_conv.expira_em <= pg_catalog.now() or b.estado = 'cancelado' then
    perform interno.falhar('convite_coorganizacao_invalido');
  end if;
  if b.organizador_id = v_perfil then
    perform interno.falhar('organizador_nao_pode');
  end if;
  if exists (select 1 from public.bolao_papel bp where bp.bolao_id = b.id and bp.papel = 'coorganizador' and bp.ativo) then
    perform interno.falhar('coorganizador_ja_definido');
  end if;
  insert into public.bolao_papel (bolao_id, perfil_id, papel, ativo) values (b.id, v_perfil, 'coorganizador', true)
  on conflict (bolao_id, perfil_id, papel) do update set ativo = true;
  update public.convite c set revogado_em = pg_catalog.now() where c.id = v_conv.id;
  perform public.registrar_evento(b.id, 'coorganizador_definido', v_perfil,
    pg_catalog.jsonb_build_object('perfil_ref', v_perfil));
  return pg_catalog.jsonb_build_object('bolao_id', b.id);
end;
$$;

comment on function public.aceitar_coorganizacao(text) is 'rpc:autenticado';

create function public.remover_coorganizador(p_bolao_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  perform public.travar_bolao(p_bolao_id);
  update public.convite c set revogado_em = pg_catalog.now()
   where c.bolao_id = p_bolao_id and c.finalidade = 'coorganizacao' and c.revogado_em is null;
  update public.bolao_papel bp set ativo = false
   where bp.bolao_id = p_bolao_id and bp.papel = 'coorganizador' and bp.ativo;
  if found then
    perform public.registrar_evento(p_bolao_id, 'coorganizador_removido', interno.perfil_atual(), '{}'::jsonb);
  end if;
end;
$$;

comment on function public.remover_coorganizador(uuid) is 'rpc:autenticado';

-- Pendências do painel (F04.7 lê título e detalhe; tipo, quantidade e rota para a navegação).
create or replace function interno.pendencias_painel(p_bolao_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with n as (
    select
      (select count(*)::int from public.fila_entrada f
        where f.bolao_id = p_bolao_id and f.motivo = 'aprovacao' and f.estado = 'aguardando') as pedidos,
      (select count(*)::int from public.fila_entrada f
        where f.bolao_id = p_bolao_id and f.motivo = 'lotacao' and f.estado in ('aguardando', 'ofertada')) as fila)
  select coalesce(pg_catalog.jsonb_agg(x.item order by x.ordem), '[]'::jsonb)
    from (
      select 1 as ordem, pg_catalog.jsonb_build_object('tipo', 'pedidos_entrada', 'quantidade', n.pedidos,
               'rota', '/bolao/' || p_bolao_id::text || '/pedidos', 'titulo', 'Pedidos de entrada',
               'detalhe', n.pedidos::text || case when n.pedidos = 1 then ' pessoa esperando sua aprovação'
                                                  else ' pessoas esperando sua aprovação' end) as item
        from n where n.pedidos > 0
      union all
      select 2, pg_catalog.jsonb_build_object('tipo', 'fila', 'quantidade', n.fila,
               'rota', '/bolao/' || p_bolao_id::text, 'titulo', 'Lista de espera',
               'detalhe', n.fila::text || case when n.fila = 1 then ' pessoa na fila' else ' pessoas na fila' end)
        from n where n.fila > 0) x;
$$;

revoke execute on function interno.gerar_token_coorganizacao() from public, anon, authenticated;
revoke execute on function public.convidar_coorganizador(uuid), public.aceitar_coorganizacao(text),
  public.remover_coorganizador(uuid) from public, anon, authenticated;
grant execute on function public.convidar_coorganizador(uuid), public.aceitar_coorganizacao(text),
  public.remover_coorganizador(uuid) to authenticated;
