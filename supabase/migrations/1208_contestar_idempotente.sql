-- Revisão da F12: repetir a mesma contestação (resposta perdida na rede, toque duplo) devolve o
-- repasse já contestado, sem novo evento nem aviso, como o "Recebi". Motivo diferente continua
-- exigindo novo envio do organizador.
create or replace function public.contestar_repasse(p_premio_participante_id uuid, p_motivo text)
returns public.premio_participante
language plpgsql security definer
set search_path = ''
as $$
declare
  b public.bolao := interno.travar_meu_repasse(p_premio_participante_id);
  pp public.premio_participante;
  v_motivo text := pg_catalog.btrim(p_motivo);
  v_evento bigint;
begin
  select * into pp from public.premio_participante where id = p_premio_participante_id;
  if pp.estado = 'contestado' and pp.contestacao_motivo is not distinct from v_motivo then
    return pp;
  end if;
  if b.estado <> 'rateado' or pp.estado <> 'enviado' then perform interno.falhar('estado_invalido'); end if;
  if v_motivo is null or pg_catalog.char_length(v_motivo) not between 5 and 500 then
    perform interno.falhar('motivo_invalido');
  end if;
  update public.premio_participante set estado = 'contestado', contestacao_motivo = v_motivo
    where id = pp.id returning * into pp;
  v_evento := public.registrar_evento(b.id, 'repasse_contestado', interno.perfil_atual(),
    pg_catalog.jsonb_build_object('premio_participante_id', pp.id));
  perform interno.enfileirar_aviso(b.organizador_id, 'repasse_contestado', b.id,
    'premio:' || pp.id || ':contestado:' || v_evento);
  perform realtime.send('{}'::jsonb, 'rateio', 'bolao:' || b.id, true);
  return pp;
end;
$$;
