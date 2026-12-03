-- F09.3: comandos do organizador acrescentam versões sob a trava do bolão.
create function interno.jogo_selado_para_registro(p_jogo_id uuid)
returns public.jogo
language plpgsql
stable
set search_path = ''
as $$
declare
  v_jogo public.jogo;
begin
  select j.* into v_jogo from public.jogo j
  join public.lista_jogos l on l.id = j.lista_id
  where j.id = p_jogo_id and l.selada_em is not null;
  if not found then
    perform interno.falhar('jogo_inexistente');
  end if;
  return v_jogo;
end;
$$;

create function interno.resumo_registro_jogo(p_jogo public.jogo)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'jogo_id', p_jogo.id, 'versao', v.versao, 'status', v.status,
    'registrados', c.registrados, 'total', c.total)
  from interno.registro_vigente v
  cross join lateral (
    select pg_catalog.count(*) filter (where r.status in ('registrado', 'corrigido')) as registrados,
           pg_catalog.count(*) as total
    from public.jogo j
    left join interno.registro_vigente r on r.jogo_id = j.id
    where j.lista_id = p_jogo.lista_id
  ) c
  where v.jogo_id = p_jogo.id;
$$;

create function public.marcar_registro_jogo(p_jogo_id uuid, p_volante int, p_chave text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_jogo public.jogo := interno.jogo_selado_para_registro(p_jogo_id);
  b public.bolao;
  v_atual interno.registro_vigente;
  v_agora timestamptz;
  v_resultado jsonb;
  v_escopo text;
  v_ator uuid;
begin
  b := public.travar_bolao((select l.bolao_id from public.lista_jogos l where l.id = v_jogo.lista_id));
  perform public.exigir_papel(b.id, array['organizador']);

  if p_chave is null or pg_catalog.char_length(p_chave) not between 8 and 200 then
    perform interno.falhar('chave_invalida');
  end if;
  v_escopo := 'marcar_registro_jogo:' || b.id;
  if not public.executar_idempotente(p_chave, v_escopo,
    pg_catalog.jsonb_build_object('jogo_id', p_jogo_id, 'volante', p_volante)) then
    return interno.resultado_comando(p_chave, v_escopo);
  end if;

  if b.estado <> 'montado' then
    perform interno.falhar('estado_invalido');
  end if;
  v_agora := interno.agora();
  if v_agora >= (select c.sorteio_previsto_em from public.concurso c where c.id = b.concurso_id) then
    perform interno.falhar('prazo_encerrado');
  end if;
  if p_volante is null or p_volante < 1 then
    perform interno.falhar('volante_invalido');
  end if;

  select r.* into v_atual from interno.registro_vigente r where r.jogo_id = p_jogo_id;
  if v_atual.status is null or v_atual.status not in ('registrado', 'corrigido') then
    v_ator := interno.perfil_atual();
    insert into public.registro_jogo (jogo_id, versao, status, volante, registrado_em, declarado_em, ator_id)
    values (p_jogo_id, coalesce(v_atual.versao, 0) + 1, 'registrado', p_volante, v_agora, v_agora, v_ator);
    perform public.registrar_evento(b.id, 'jogo_marcado', v_ator,
      pg_catalog.jsonb_build_object('ordem', v_jogo.ordem, 'volante', p_volante));
  end if;

  v_resultado := interno.resumo_registro_jogo(v_jogo);
  perform interno.gravar_resultado_comando(p_chave, v_escopo, v_resultado);
  return v_resultado;
end;
$$;

create function public.corrigir_registro_jogo(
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

comment on function public.marcar_registro_jogo(uuid, int, text) is 'rpc:autenticado';
comment on function public.corrigir_registro_jogo(uuid, smallint[], text, uuid, text) is 'rpc:autenticado';
revoke execute on function
  interno.jogo_selado_para_registro(uuid),
  interno.resumo_registro_jogo(public.jogo),
  public.marcar_registro_jogo(uuid, int, text),
  public.corrigir_registro_jogo(uuid, smallint[], text, uuid, text)
  from public, anon, authenticated;
grant execute on function
  public.marcar_registro_jogo(uuid, int, text),
  public.corrigir_registro_jogo(uuid, smallint[], text, uuid, text)
  to authenticated;
