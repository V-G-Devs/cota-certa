-- X15 e carteira usam o perfil do titular para distinguir as próprias parcelas.
-- O ID só sai nas parcelas de quem chama: o perfil de terceiros não vai para o cliente.
create or replace function public.ler_devolucoes(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_perfil uuid;
  v_eh_org boolean;
  v_eh_coorg boolean;
  v_eh_part boolean;
  v_resultado jsonb;
begin
  if not exists (select 1 from public.bolao b where b.id = p_bolao_id) then
    perform interno.falhar('bolao_inexistente');
  end if;

  v_perfil := interno.perfil_atual();
  v_eh_org := interno.tem_papel(p_bolao_id, array['organizador']);
  v_eh_coorg := interno.tem_papel(p_bolao_id, array['coorganizador']);
  v_eh_part := interno.tem_papel(p_bolao_id, array['participante']);

  if not v_eh_org then
    if v_eh_coorg or not v_eh_part then
      perform interno.falhar('sem_permissao');
    end if;
  end if;

  select coalesce(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'ajuste_id', a.id,
        'cota_numero', coalesce(
          c.numero,
          (select min(c2.numero) from public.cota c2 where c2.reserva_id = a.reserva_id)
        ),
        -- Só o próprio perfil: o organizador distingue os demais pelo nome curto.
        'titular_id', case when a.titular_origem_perfil_id = v_perfil then v_perfil end,
        'titular_nome_curto', coalesce(pa.nome_curto, 'Participante'),
        'tipo', a.tipo,
        'valor_devido_ct', a.valor_ct,
        'valor_devolvido_ct', a.valor_devolvido_ct,
        'estado', a.estado
      )
      order by a.criado_em asc, a.id asc
    ),
    '[]'::jsonb
  )
    into v_resultado
    from public.ajuste_cota a
    left join public.cota c on c.id = a.cota_id
    left join public.participante pa on pa.id = a.titular_origem_id
   where a.bolao_id = p_bolao_id
     and a.tipo <> 'transferencia'
     and (v_eh_org or a.titular_origem_perfil_id = v_perfil);

  return v_resultado;
end;
$$;

revoke execute on function public.ler_devolucoes(uuid) from public, anon, authenticated;
grant execute on function public.ler_devolucoes(uuid) to authenticated;
