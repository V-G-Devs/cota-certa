-- O estado distingue criação e publicação de novas reservas. Obrigações existentes seguem.
create or replace function interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_estado text;
  v_organizador uuid;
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
    perform interno.falhar('bolao_suspenso');
  end if;
end;
$$;

revoke execute on function interno.exigir_sem_suspensao(uuid, uuid) from public, anon, authenticated;
