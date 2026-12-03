-- F05.7: cadastro manual pelo organizador (D-13.7). Participante sem conta (perfil_id nulo, origem
-- presencial); aceite da versão vigente com origem presencial e o 18+ informado pelo organizador.
-- Respeita máximo por pessoa, participantes_max, disponibilidade e prazo; ignora exige_aprovacao.
-- "Pago em dinheiro" é da conciliação (F06).

create function public.reservar_presencial(p_bolao_id uuid, p_nome text, p_quantidade int, p_declarou_18 boolean,
  p_chave_idempotencia text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  b public.bolao;
  v_vigente int;
  v_part uuid;
  v_res jsonb;
  v_chave text;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  if p_chave_idempotencia is null or pg_catalog.char_length(p_chave_idempotencia) not between 1 and 120 then
    perform interno.falhar('chave_invalida');
  end if;
  v_chave := 'reservar_presencial:' || p_chave_idempotencia;
  b := public.travar_bolao(p_bolao_id);
  if not public.executar_idempotente(v_chave, 'reservar_presencial', pg_catalog.jsonb_build_object(
       'bolao_id', p_bolao_id::text, 'quantidade', p_quantidade)) then
    return interno.resultado_comando(v_chave, 'reservar_presencial');
  end if;
  perform interno.exigir_reserva_aberta(b);
  select max(cv.versao) into v_vigente from public.combinado_versao cv where cv.bolao_id = p_bolao_id;
  perform interno.validar_entrada(p_bolao_id, p_nome, p_declarou_18, v_vigente);
  perform interno.exigir_quantidade(b, null, p_quantidade);

  v_part := interno.garantir_participante(p_bolao_id, null, p_nome, 'presencial');
  perform interno.registrar_aceite(v_part, p_bolao_id, v_vigente, true, 'presencial', v_perfil);
  v_res := interno.alocar_reserva(p_bolao_id, v_part, p_quantidade, null);
  perform public.registrar_evento(p_bolao_id, 'cota_cadastrada_pelo_organizador', v_perfil, pg_catalog.jsonb_build_object(
    'reserva_id', v_res ->> 'reserva_id', 'quantidade', p_quantidade, 'numeros', v_res -> 'numeros'));
  v_res := v_res || pg_catalog.jsonb_build_object('participante_id', v_part);
  perform interno.gravar_resultado_comando(v_chave, 'reservar_presencial', v_res);
  return v_res;
end;
$$;

comment on function public.reservar_presencial(uuid, text, int, boolean, text) is 'rpc:autenticado';

revoke execute on function public.reservar_presencial(uuid, text, int, boolean, text) from public, anon, authenticated;
grant execute on function public.reservar_presencial(uuid, text, int, boolean, text) to authenticated;
