-- F04.4: leitura do rascunho pelo organizador (assistente B01–B05 e Edge simular_jogos).
-- Mesma projeção de interno.projetar_rascunho; nunca traz a chave Pix em claro.

create function public.ler_rascunho(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  return interno.projetar_rascunho(p_bolao_id);
end;
$$;

comment on function public.ler_rascunho(uuid) is 'rpc:autenticado';

revoke execute on function public.ler_rascunho(uuid) from public, anon, authenticated;
grant execute on function public.ler_rascunho(uuid) to authenticated;
