-- F04.8: leitura da chave Pix vigente (decifrada) só pelo serviço, para o BR Code (Pix de teste aqui,
-- Pix da cota na F06). A chave em claro nunca chega ao cliente por RPC; só dentro do "copia e cola"
-- que a Edge devolve ao próprio organizador (D-13.28, D-14.7).

-- Versão corrente; em rascunho, a versão 1 ainda sem vigente_desde. codigo = convite de participação ativo.
create function interno.ler_chave_pix_vigente(p_bolao_id uuid)
returns table (versao int, tipo text, chave text, nome_recebedor text, mascara text, organizador_id uuid, codigo text)
language sql
stable
security definer
set search_path = ''
as $$
  select k.versao, k.tipo, interno.decifrar_chave_pix(k.chave_cifrada), k.nome_recebedor, k.mascara, b.organizador_id,
         (select c.codigo from public.convite c
           where c.bolao_id = b.id and c.finalidade = 'participacao' and c.revogado_em is null
             and (c.expira_em is null or c.expira_em > pg_catalog.now())
           order by c.criado_em desc limit 1)
    from public.bolao b
    join public.chave_pix_historico k on k.bolao_id = b.id
   where b.id = p_bolao_id
     and ((b.estado = 'rascunho' and k.versao = 1)
          or (b.estado <> 'rascunho' and k.vigente_desde is not null and k.vigente_ate is null))
   order by k.versao desc
   limit 1;
$$;

-- Chamada pela Edge gerar_pix_teste com a chave de serviço, depois de validar o JWT do usuário:
-- p_auth_id é o `sub` do JWT. Só o organizador do bolão recebe os dados; registra pix_teste_gerado.
-- Não é RPC do app (sem EXECUTE para anon/authenticated).
create function public.servico_pix_teste(p_bolao_id uuid, p_auth_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid;
  v record;
begin
  select p.id into v_perfil from public.perfil p where p.auth_id = p_auth_id;
  if v_perfil is null then
    perform interno.falhar('sem_permissao');
  end if;
  if not exists (select 1 from public.bolao b where b.id = p_bolao_id and b.organizador_id = v_perfil) then
    perform interno.falhar('sem_permissao');
  end if;
  select x.* into v from interno.ler_chave_pix_vigente(p_bolao_id) x;
  if v.chave is null then
    perform interno.falhar('chave_pix_ausente');
  end if;
  perform public.registrar_evento(p_bolao_id, 'pix_teste_gerado', v_perfil,
    pg_catalog.jsonb_build_object('chave_versao', v.versao));
  return pg_catalog.jsonb_build_object('versao', v.versao, 'tipo', v.tipo, 'chave', v.chave,
    'nome_recebedor', v.nome_recebedor, 'mascara', v.mascara, 'codigo', v.codigo);
end;
$$;

revoke execute on function interno.ler_chave_pix_vigente(uuid) from public, anon, authenticated;
grant execute on function interno.ler_chave_pix_vigente(uuid) to service_role;
revoke execute on function public.servico_pix_teste(uuid, uuid) from public, anon, authenticated;
grant execute on function public.servico_pix_teste(uuid, uuid) to service_role;
