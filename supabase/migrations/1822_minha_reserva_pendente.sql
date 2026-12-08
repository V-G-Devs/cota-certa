-- PGX-462: quem fecha o Pix depois de reservar precisa de um caminho de volta para pagar.
-- A Carteira pergunta pela reserva ativa e ainda não paga de quem está logado neste bolão.

create function public.minha_reserva_pendente(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_res jsonb;
begin
  select pg_catalog.jsonb_build_object('reserva_id', r.id, 'expira_em', r.expira_em)
    into v_res
    from public.reserva r
    join public.participante pa on pa.id = r.participante_id
   where r.bolao_id = p_bolao_id
     and pa.perfil_id = v_perfil
     and r.estado = 'ativa'
     and not exists (
       select 1 from public.pagamento p
        where p.reserva_id = r.id and p.estado = 'confirmado'
     )
   order by r.criada_em desc, r.id desc
   limit 1;
  return v_res;
end;
$$;

comment on function public.minha_reserva_pendente(uuid) is 'rpc:autenticado';

revoke execute on function public.minha_reserva_pendente(uuid) from public, anon, authenticated;
grant execute on function public.minha_reserva_pendente(uuid) to authenticated;
