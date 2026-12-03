create function public.listar_avisos(p_antes timestamptz default null, p_limite int default 30)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_limite int := greatest(1, least(100, coalesce(p_limite, 30)));
  v_corte timestamptz;
  v_itens jsonb;
  v_nao_lidas bigint;
begin
  select n.data_alvo into v_corte
    from public.notificacao n
   where n.destinatario_id = v_perfil and n.data_alvo <= now()
     and (p_antes is null or n.data_alvo < p_antes)
   order by n.data_alvo desc
   offset (v_limite - 1) limit 1;

  -- O cursor representa só um instante. Mantém na mesma página todos os
  -- avisos com esse instante para que a próxima página não pule nenhum.
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id', n.id, 'tipo', n.tipo, 'titulo', n.titulo, 'corpo', n.corpo,
    'link', n.link, 'bolao_id', n.bolao_id, 'criada_em', n.criada_em,
    'lida', n.lida_em is not null
  ) order by n.data_alvo desc, n.id), '[]'::jsonb) into v_itens
    from public.notificacao n
   where n.destinatario_id = v_perfil and n.data_alvo <= now()
     and (p_antes is null or n.data_alvo < p_antes)
     and (v_corte is null or n.data_alvo >= v_corte);

  select count(*) into v_nao_lidas from public.notificacao n
   where n.destinatario_id = v_perfil and n.data_alvo <= now() and n.lida_em is null;

  return pg_catalog.jsonb_build_object(
    'itens', v_itens,
    'proximo_cursor', case when exists (
      select from public.notificacao n where n.destinatario_id = v_perfil and n.data_alvo < v_corte
    ) then v_corte end,
    'nao_lidas', v_nao_lidas
  );
end;
$$;

create function public.marcar_notificacao_lida(p_notificacao_id uuid)
returns timestamptz
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_lida timestamptz;
begin
  update public.notificacao n
     set lida_em = coalesce(n.lida_em, now())
   where n.id = p_notificacao_id and n.destinatario_id = v_perfil
   returning n.lida_em into v_lida;
  if not found then
    perform interno.falhar('aviso_inexistente');
  end if;
  return v_lida;
end;
$$;

comment on function public.listar_avisos(timestamptz, int) is 'rpc:autenticado';
comment on function public.marcar_notificacao_lida(uuid) is 'rpc:autenticado';
revoke all on function public.listar_avisos(timestamptz, int),
  public.marcar_notificacao_lida(uuid) from public, anon, authenticated, service_role;
grant execute on function public.listar_avisos(timestamptz, int),
  public.marcar_notificacao_lida(uuid) to authenticated;

alter publication supabase_realtime add table public.notificacao;
