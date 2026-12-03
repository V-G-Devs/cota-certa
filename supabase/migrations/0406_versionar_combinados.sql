-- F04.6: nova versão dos combinados antes do primeiro pagamento confirmado (D-14.4). Quem aceitou a
-- versão antiga aceita a nova para reservar mais (F05); quem não aceitar desiste com devolução (F06).

create function public.versionar_combinados(p_bolao_id uuid, p_alteracoes jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_alt jsonb := coalesce(p_alteracoes, '{}'::jsonb);
  b public.bolao;
  v_perfil uuid;
  v_versao int;
  v_conteudo jsonb;
  v_hash bytea;
begin
  b := public.travar_bolao(p_bolao_id);
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  v_perfil := interno.perfil_atual();
  if b.estado <> 'aberto' then
    perform interno.falhar('estado_invalido');
  end if;
  if exists (select 1 from public.combinado_versao c where c.bolao_id = p_bolao_id and c.travado_em is not null) then
    perform interno.falhar('regras_travadas');
  end if;
  if pg_catalog.jsonb_typeof(v_alt) <> 'object' or v_alt = '{}'::jsonb
     or exists (select 1 from pg_catalog.jsonb_object_keys(v_alt) k where k <> all (array['modo_numeros', 'formato'])) then
    perform interno.falhar('campo_desconhecido');
  end if;
  if v_alt ? 'modo_numeros' and coalesce(v_alt ->> 'modo_numeros', '') <> all (array['sugestoes', 'surpresinha', 'manual']) then
    perform interno.falhar('campo_invalido', 'modo_numeros');
  end if;
  if v_alt ? 'formato' and coalesce(v_alt ->> 'formato', '') <> all (array['so6', 'equilibrado', 'concentrado']) then
    perform interno.falhar('campo_invalido', 'formato');
  end if;

  update public.bolao
     set modo_numeros = coalesce(v_alt ->> 'modo_numeros', modo_numeros),
         formato = coalesce(v_alt ->> 'formato', formato)
   where id = p_bolao_id;

  select coalesce(max(c.versao), 0) + 1 into v_versao from public.combinado_versao c where c.bolao_id = p_bolao_id;
  v_conteudo := interno.conteudo_combinados(p_bolao_id);
  v_hash := interno.hash_combinados(v_conteudo);
  insert into public.combinado_versao (bolao_id, versao, conteudo, hash, publicado_em)
  values (p_bolao_id, v_versao, v_conteudo, v_hash, pg_catalog.now());

  perform public.registrar_evento(p_bolao_id, 'combinados_versionados', v_perfil, pg_catalog.jsonb_build_object(
    'versao', v_versao, 'hash', pg_catalog.encode(v_hash, 'hex'),
    'campos', (select pg_catalog.jsonb_agg(k order by k) from pg_catalog.jsonb_object_keys(v_alt) k)));

  return pg_catalog.jsonb_build_object('versao', v_versao, 'hash_hex', pg_catalog.encode(v_hash, 'hex'));
end;
$$;

comment on function public.versionar_combinados(uuid, jsonb) is 'rpc:autenticado';

revoke execute on function public.versionar_combinados(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.versionar_combinados(uuid, jsonb) to authenticated;
