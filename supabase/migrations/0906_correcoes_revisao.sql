-- F09 (revisão): correções da revisão da fase.
--
-- 1. corrigir_registro_jogo depois de concluir_registro (bolão 'registrado'): a partição está fechada
--    e a devolução dos não registrados já foi gravada. Só vale trocar as dezenas de um jogo registrado
--    ou corrigido (D-14.1, com prova). Desfazer um jogo registrado o deixaria fora do prêmio e sem
--    devolução; corrigir um jogo declarado não registrado o poria no prêmio com a devolução já paga.
--    Os dois casos viram estado_invalido.
create or replace function public.corrigir_registro_jogo(
  p_jogo_id uuid, p_dezenas_reais smallint[], p_motivo text, p_prova_arquivo_id uuid, p_chave text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_jogo public.jogo := interno.jogo_selado_para_registro(p_jogo_id);
  b public.bolao;
  v_config public.config_loteria;
  v_atual public.registro_jogo;
  v_agora timestamptz;
  v_escopo text;
  v_resultado jsonb;
  v_ator uuid;
  v_versao int;
  v_motivo text := nullif(pg_catalog.btrim(p_motivo), '');
begin
  b := public.travar_bolao((select l.bolao_id from public.lista_jogos l where l.id = v_jogo.lista_id));
  perform public.exigir_papel(b.id, array['organizador']);

  if p_chave is null or pg_catalog.char_length(p_chave) not between 8 and 200 then
    perform interno.falhar('chave_invalida');
  end if;
  v_escopo := 'corrigir_registro_jogo:' || b.id;
  if not public.executar_idempotente(p_chave, v_escopo, pg_catalog.jsonb_build_object(
    'jogo_id', p_jogo_id, 'dezenas_reais', p_dezenas_reais,
    'motivo', v_motivo, 'prova_arquivo_id', p_prova_arquivo_id)) then
    return interno.resultado_comando(p_chave, v_escopo);
  end if;

  if b.estado not in ('montado', 'registrado') then
    perform interno.falhar('estado_invalido');
  end if;
  v_agora := interno.agora();
  if v_agora >= (select c.sorteio_previsto_em from public.concurso c where c.id = b.concurso_id) then
    perform interno.falhar('prazo_encerrado');
  end if;
  if b.estado = 'registrado' and p_prova_arquivo_id is null then
    perform interno.falhar('prova_obrigatoria');
  end if;
  if pg_catalog.char_length(v_motivo) > 500 then
    perform interno.falhar('motivo_invalido');
  end if;

  select r.* into v_atual from public.registro_jogo r where r.jogo_id = p_jogo_id
  order by r.versao desc limit 1;
  if b.estado = 'registrado'
     and (p_dezenas_reais is null or v_atual.status is null or v_atual.status not in ('registrado', 'corrigido')) then
    perform interno.falhar('estado_invalido');
  end if;
  v_versao := coalesce(v_atual.versao, 0) + 1;
  v_ator := interno.perfil_atual();

  if p_dezenas_reais is null then
    insert into public.registro_jogo (jogo_id, versao, status, volante, declarado_em, motivo, prova_arquivo_id, ator_id)
    values (p_jogo_id, v_versao, 'desfeito', v_atual.volante, v_agora, v_motivo, p_prova_arquivo_id, v_ator);
    perform public.registrar_evento(b.id, 'registro_desfeito', v_ator,
      pg_catalog.jsonb_build_object('ordem', v_jogo.ordem, 'motivo', v_motivo));
  else
    v_config := public.config_vigente(b.id);
    if not interno.dezenas_validas(p_dezenas_reais, v_config.universo) then
      perform interno.falhar('dezenas_invalidas');
    end if;
    if v_motivo is null then
      perform interno.falhar('motivo_obrigatorio');
    end if;

    insert into public.registro_jogo (jogo_id, versao, status, volante, dezenas_reais, custo_real_ct,
      registrado_em, declarado_em, motivo, prova_arquivo_id, ator_id)
    values (p_jogo_id, v_versao, 'corrigido', v_atual.volante, p_dezenas_reais,
      interno.combinacoes(pg_catalog.cardinality(p_dezenas_reais), v_config.base) * v_config.preco_base_ct,
      coalesce(v_atual.registrado_em, v_agora), v_agora, v_motivo, p_prova_arquivo_id, v_ator);
    perform public.registrar_evento(b.id, 'jogo_corrigido', v_ator, pg_catalog.jsonb_build_object(
      'ordem', v_jogo.ordem, 'dezenas_planejadas', v_jogo.dezenas, 'dezenas_reais', p_dezenas_reais, 'motivo', v_motivo));
    perform interno.enfileirar_aviso_membros(b.id, 'jogo_corrigido',
      'jogo:' || p_jogo_id || ':corrigido:' || v_versao,
      pg_catalog.jsonb_build_object('ordem', v_jogo.ordem), array['participante', 'coorganizador']);
  end if;

  v_resultado := interno.resumo_registro_jogo(v_jogo);
  perform interno.gravar_resultado_comando(p_chave, v_escopo, v_resultado);
  return v_resultado;
end;
$$;

comment on function public.corrigir_registro_jogo(uuid, smallint[], text, uuid, text) is 'rpc:autenticado';
revoke execute on function public.corrigir_registro_jogo(uuid, smallint[], text, uuid, text) from public, anon, authenticated;
grant execute on function public.corrigir_registro_jogo(uuid, smallint[], text, uuid, text) to authenticated;
