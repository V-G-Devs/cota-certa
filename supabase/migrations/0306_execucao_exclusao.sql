-- F03.7: execução da exclusão no banco (04, fluxo 2), sem Edge Function: apagar a linha de
-- auth.users revoga identidades, sessões e refresh tokens. Roda pelo pg_cron a cada 15 minutos.

-- Desvincula o titular. F05 (participante e participante_privado) e F12 (chave de prêmio) trocam o
-- corpo acrescentando os seus passos e mantendo estes. Preserva aceite_conta, evento_auditoria,
-- papéis e FKs históricas.
create function interno.desvincular_titular(p_perfil_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_auth uuid;
  v_bolao record;
begin
  select p.auth_id into v_auth from public.perfil p where p.id = p_perfil_id for update;
  if not found then
    perform interno.falhar('perfil_inexistente');
  end if;

  -- co-organização acaba (o co-organizador é contato de reserva; não há como manter sem a pessoa)
  update public.bolao_papel bp set ativo = false
   where bp.perfil_id = p_perfil_id and bp.papel = 'coorganizador' and bp.ativo;

  -- rascunhos que a pessoa organiza são cancelados, com evento sem dado pessoal
  for v_bolao in
    select b.id from public.bolao b
     where b.organizador_id = p_perfil_id and b.estado = 'rascunho'
     order by b.id
  loop
    perform public.travar_bolao(v_bolao.id);
    update public.bolao b
       set estado = 'cancelado', cancelado_motivo = 'conta_excluida',
           -- bolao_config_congelada_check: fora de rascunho a versão fica congelada
           config_versao_id = coalesce(b.config_versao_id, (public.config_vigente(b.id)).id)
     where b.id = v_bolao.id;
    perform public.registrar_evento(v_bolao.id, 'bolao_cancelado', null, '{"motivo": "conta_excluida"}'::jsonb);
  end loop;

  update public.perfil p
     set nome = null, nome_curto = 'Participante removido', status = 'excluido'
   where p.id = p_perfil_id;

  -- caixa de avisos do titular (F14.1, chave perfil.id): texto pessoal, sem valor de histórico
  delete from public.notificacao n where n.destinatario_id = p_perfil_id;

  if v_auth is not null then
    -- o log de auditoria do GoTrue guarda telefone e IP e não tem FK para auth.users
    delete from auth.audit_log_entries a where a.payload ->> 'actor_id' = v_auth::text;
    delete from auth.users u where u.id = v_auth;     -- perfil.auth_id vira null pela FK
  end if;
end;
$$;

-- Executa um pedido: sem impedimentos conclui; com impedimentos agenda. Devolve o novo estado.
create function interno.executar_exclusao(p_pedido_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.pedido_privacidade;
  v_impedimentos jsonb;
begin
  select pp.* into v from public.pedido_privacidade pp where pp.id = p_pedido_id for update;
  if not found then
    perform interno.falhar('pedido_nao_encontrado');
  end if;
  if v.estado = 'concluido' then
    return v.estado;
  end if;

  if v.perfil_id is not null then
    perform 1 from public.perfil p where p.id = v.perfil_id for update;
    v_impedimentos := interno.impedimentos_json(v.perfil_id);
  else
    v_impedimentos := '[]'::jsonb;
  end if;

  if pg_catalog.jsonb_array_length(v_impedimentos) > 0 then
    update public.pedido_privacidade pp
       set estado = 'agendado', impedimentos = v_impedimentos,
           liberacao_prevista = (select pg_catalog.max((i ->> 'liberacao_prevista')::timestamptz)
                                   from pg_catalog.jsonb_array_elements(v_impedimentos) i)
     where pp.id = v.id;
    return 'agendado';
  end if;

  if v.perfil_id is not null then
    perform interno.desvincular_titular(v.perfil_id);
  end if;
  update public.pedido_privacidade pp
     set estado = 'concluido', concluido_em = pg_catalog.now(), impedimentos = '[]'::jsonb,
         retido = '["aceites_de_documentos", "historico_dos_boloes"]'::jsonb,
         ultima_falha = null, ultima_falha_em = null
   where pp.id = v.id;
  return 'concluido';
end;
$$;

-- Processa os pendentes; erro num pedido fica registrado nele e não para os outros (a
-- subtransação desfaz só a parte daquele pedido). Devolve quantos concluíram.
create function interno.processar_pedidos_privacidade(p_limite int default 50)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_concluidos int := 0;
  v_estado text;
begin
  for v_id in
    select pp.id from public.pedido_privacidade pp
     where pp.estado in ('solicitado', 'agendado')
     -- pedidos novos primeiro (prazo de 30 dias): agendados ficam meses na fila e não podem tomar o lote
     order by (pp.estado = 'agendado'), pp.confirmado_em
     limit greatest(coalesce(p_limite, 50), 0)
     for update skip locked
  loop
    begin
      v_estado := interno.executar_exclusao(v_id);
      if v_estado = 'concluido' then
        v_concluidos := v_concluidos + 1;
      end if;
    exception when others then
      update public.pedido_privacidade pp
         set ultima_falha = pg_catalog.left(sqlerrm, 500), ultima_falha_em = pg_catalog.now()
       where pp.id = v_id;
    end;
  end loop;
  return v_concluidos;
end;
$$;

revoke execute on function interno.desvincular_titular(uuid), interno.executar_exclusao(uuid),
  interno.processar_pedidos_privacidade(int) from public, anon, authenticated, service_role;

-- Job: sem segredo no texto (roda como o dono, postgres).
select cron.schedule('processar_pedidos_privacidade', '*/15 * * * *', 'select interno.processar_pedidos_privacidade()');
