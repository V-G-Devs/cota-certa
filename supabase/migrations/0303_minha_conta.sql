-- F03.4: minha conta (X01), edição do nome com revisão e recursos do login (A04).

-- Formato único de ler_minha_conta e atualizar_perfil. A F03.6 troca o corpo para preencher
-- pedido_privacidade (mesma assinatura).
create function interno.minha_conta_json(p_perfil_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'perfil_id', p.id,
    'nome', p.nome,
    'nome_curto', p.nome_curto,
    'telefone', case when u.phone is null or u.phone = '' then null
                     else '+' || pg_catalog.ltrim(u.phone, '+') end,
    'verificado_em', p.verificado_em,
    'revisao', p.revisao,
    'status', p.status,
    'aceites_pendentes', interno.aceites_pendentes(p.id),
    'ja_aceitou', exists (select 1 from public.aceite_conta a where a.perfil_id = p.id),
    'pedido_privacidade', null)
    from public.perfil p
    left join auth.users u on u.id = p.auth_id
   where p.id = p_perfil_id;
$$;

create function public.ler_minha_conta()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_id uuid;
begin
  v_id := interno.perfil_atual();          -- nao_autenticado, perfil_inexistente
  return interno.minha_conta_json(v_id);
end;
$$;

comment on function public.ler_minha_conta() is 'rpc:autenticado';

create function public.atualizar_perfil(p_nome text, p_nome_curto text, p_revisao int)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v public.perfil;
  v_nome text := pg_catalog.regexp_replace(pg_catalog.btrim(coalesce(p_nome, '')), '\s+', ' ', 'g');
  v_curto text := pg_catalog.regexp_replace(pg_catalog.btrim(coalesce(p_nome_curto, '')), '\s+', ' ', 'g');
begin
  v_id := interno.perfil_atual();
  select p.* into v from public.perfil p where p.id = v_id for update;
  if v.status <> 'ativo' then
    perform interno.falhar('conta_em_exclusao');
  end if;
  if p_revisao is distinct from v.revisao then
    perform interno.falhar('revisao_conflito');
  end if;
  if pg_catalog.char_length(v_nome) not between 3 and 60 then
    perform interno.falhar('nome_invalido');
  end if;
  if p_nome_curto is null then
    v_curto := interno.nome_curto_de(v_nome);
  elsif pg_catalog.char_length(v_curto) not between 2 and 20 then
    perform interno.falhar('nome_curto_invalido');
  end if;
  update public.perfil p
     set nome = v_nome, nome_curto = v_curto, revisao = p.revisao + 1
   where p.id = v.id;
  return interno.minha_conta_json(v.id);
end;
$$;

comment on function public.atualizar_perfil(text, text, int) is 'rpc:autenticado';

-- Só a chave otp_whatsapp (nada de preço ou prazo). Sem configuração vigente → false.
create function public.ler_recursos_login()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_ligado boolean;
begin
  begin
    v_ligado := interno.recurso_ligado(null, 'otp_whatsapp');
  exception when sqlstate 'P0001' then
    v_ligado := false;
  end;
  return pg_catalog.jsonb_build_object('otp_whatsapp', coalesce(v_ligado, false));
end;
$$;

comment on function public.ler_recursos_login() is 'rpc:anon';

revoke execute on function interno.minha_conta_json(uuid) from public, anon, authenticated;
revoke execute on function public.ler_minha_conta(), public.atualizar_perfil(text, text, int), public.ler_recursos_login()
  from public, anon, authenticated;
grant execute on function public.ler_minha_conta(), public.atualizar_perfil(text, text, int) to authenticated;
grant execute on function public.ler_recursos_login() to anon, authenticated;
