-- L-68: suspensão do bolão pausa convite e novas reservas, nunca obrigações de quem já reservou.
-- O gancho é chamado sem a ação (reconciliação, item 9). Para não reescrever as RPCs da F06,
-- a RPC chamadora imediata é lida da pilha: informar o Pix já feito e desistir com devolução
-- seguem com o bolão aberto e suspenso. As demais chamadas mantêm a regra da 1508.
create or replace function interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_estado text;
  v_organizador uuid;
  v_pilha text;
begin
  if p_bolao_id is null then
    if public.suspensao_ativa('organizador', p_perfil_id, 'criar_bolao') then
      perform interno.falhar('organizador_suspenso');
    end if;
    return;
  end if;

  select b.estado, b.organizador_id into v_estado, v_organizador from public.bolao b where b.id = p_bolao_id;
  if v_estado = 'rascunho' and public.suspensao_ativa('organizador', v_organizador, 'publicar_bolao') then
    perform interno.falhar('organizador_suspenso');
  end if;
  if v_estado = 'aberto' and public.suspensao_ativa('bolao', p_bolao_id, 'reserva') then
    get diagnostics v_pilha = pg_context;
    -- Linha 1: este gancho. Linha 2: o comando da RPC que o chamou. Linha 3: a RPC.
    if pg_catalog.split_part(v_pilha, E'\n', 3)
         ~ '^PL/pgSQL function public\.(informar_pagamento|registrar_desistencia)\(' then
      return;
    end if;
    perform interno.falhar('bolao_suspenso');
  end if;
end;
$$;

revoke execute on function interno.exigir_sem_suspensao(uuid, uuid) from public, anon, authenticated;
