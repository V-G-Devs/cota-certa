-- O original é reservado ao organizador em todas as leituras de fotos.
alter policy bilhetes_originais_leitura on storage.objects using (
  case
    when bucket_id = 'bilhetes-originais'
      and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    then interno.tem_papel(((storage.foldername(name))[1])::uuid, array['organizador'])
    else false
  end
);

alter policy arquivo_membro on public.arquivo using (
  case
    when categoria = 'bilhete_original' then interno.tem_papel(bolao_id, array['organizador'])
    when categoria = 'comprovante_repasse' then
      interno.tem_papel(bolao_id, array['organizador']) or public.comprovante_repasse_visivel(id)
    when categoria = 'comprovante' then
      interno.tem_papel(bolao_id, array['organizador'])
      or enviado_por = (select p.id from public.perfil p where p.auth_id = (select auth.uid()))
    else interno.tem_papel(bolao_id, array['organizador', 'coorganizador', 'participante'])
  end
);

create function interno.transparencia_base(p_bolao_id uuid)
returns jsonb
language plpgsql stable
set search_path = ''
as $$
declare
  b public.bolao;
  f public.fechamento;
  l public.lista_jogos;
  r public.rateio;
  v_original boolean;
  v_agora timestamptz := interno.agora();
  v_prazo interval;
  v_publicado timestamptz;
  v_registro public.evento_auditoria;
  v_resultado record;
  v_fotos jsonb;
  v_foto_em timestamptz;
  v_fotos_contagens jsonb;
  v_linha jsonb;
  v_perfil uuid;
begin
  if not interno.tem_papel(p_bolao_id, array['organizador', 'coorganizador', 'participante']) then
    perform interno.falhar('sem_permissao');
  end if;
  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador', 'participante']);
  v_original := interno.tem_papel(p_bolao_id, array['organizador']);
  v_perfil := interno.perfil_atual();
  select * into b from public.bolao where id = p_bolao_id;
  select * into f from public.fechamento where bolao_id = b.id;
  select * into l from public.lista_jogos where bolao_id = b.id and selada_em is not null;
  select * into r from public.rateio where bolao_id = b.id and estado = 'confirmado';
  v_prazo := pg_catalog.make_interval(days =>
    coalesce(((public.config_vigente(b.id)).politicas_prazo ->> 'prazo_repasse_dias')::int, 5));

  select min(cv.publicado_em) into v_publicado from public.combinado_versao cv where cv.bolao_id = b.id;
  select * into v_registro from public.evento_auditoria
    where bolao_id = b.id and tipo = 'registro_concluido' order by seq desc limit 1;
  select res.id, res.estado, ra.aplicado_em into v_resultado
    from public.resultado_aplicacao ra join public.resultado res on res.id = ra.resultado_id
    where ra.bolao_id = b.id and ra.estado = res.estado and res.estado in ('oficial', 'provisorio')
    order by (res.estado = 'oficial') desc, res.versao desc limit 1;

  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'bilhete_id', bi.id, 'arquivo_id', a.id, 'redigido', not v_original,
      'caminho', a.storage_key, 'hash_hex', pg_catalog.encode(bi.hash_original, 'hex'),
      'recebido_em', bi.recebido_em, 'classificacao', bi.classificacao, 'origem_captura', bi.origem_captura,
      'carimbo', case when ct.estado = 'carimbado' then 'carimbado' else 'pendente' end
    ) order by bi.recebido_em desc, bi.evento_seq desc), '[]'::jsonb),
    min(bi.recebido_em), pg_catalog.jsonb_build_object(
      'no_prazo', count(*) filter (where bi.classificacao = 'no_prazo'),
      'depois_encerramento', count(*) filter (where bi.classificacao = 'apos_limite'),
      'depois_sorteio', count(*) filter (where bi.classificacao = 'apos_sorteio'))
  into v_fotos, v_foto_em, v_fotos_contagens
  from public.bilhete bi join public.arquivo a on a.bolao_id = b.id
    and a.id = case when v_original then bi.arquivo_original_id else bi.arquivo_redigido_id end
  left join public.carimbo_tempo ct on ct.bolao_id = b.id and ct.seq = bi.evento_seq
  where bi.bolao_id = b.id
    and not exists (select 1 from public.bilhete nova where nova.bolao_id = b.id and nova.substitui_id = bi.id);

  select coalesce(pg_catalog.jsonb_agg(marco order by ordem), '[]'::jsonb) into v_linha
  from (values
    (1, v_publicado, pg_catalog.jsonb_build_object('marco', 'compromisso_semente', 'em', v_publicado,
      'dados', pg_catalog.jsonb_build_object('compromisso_hex', pg_catalog.encode(b.compromisso_semente, 'hex')))),
    (2, coalesce(f.corte_em, b.fecha_em), case when f.corte_em is not null then
      pg_catalog.jsonb_build_object('marco', 'fechamento', 'em', f.corte_em)
      else pg_catalog.jsonb_build_object('marco', 'fechamento', 'previsto_em', b.fecha_em) end),
    (3, f.finalizado_em, pg_catalog.jsonb_build_object('marco', 'fim_conciliacao', 'em', f.finalizado_em,
      'dados', pg_catalog.jsonb_build_object(
        'cotas_entraram', (select count(*) from public.cota_elegivel ce where ce.fechamento_id = f.id),
        'cotas_ficaram_de_fora', coalesce((select (dados_publicaveis->>'cotas_fora')::int from public.evento_auditoria
          where bolao_id = b.id and tipo = 'conciliacao_encerrada' order by seq desc limit 1), 0)))),
    (4, l.selada_em, pg_catalog.jsonb_build_object('marco', 'lista_selada', 'em', l.selada_em,
      'dados', pg_catalog.jsonb_build_object('codigo_publico', l.codigo_publico, 'origem', l.origem_selo))),
    (5, v_registro.ocorrido_em, pg_catalog.jsonb_build_object('marco', 'registro', 'em', v_registro.ocorrido_em,
      'dados', pg_catalog.jsonb_build_object('registrados', v_registro.dados_publicaveis->'registrados',
        'nao_registrados', (select count(*) from public.jogo j join interno.registro_vigente rv on rv.jogo_id = j.id
          where j.lista_id = l.id and rv.status = 'nao_registrado'),
        'devolucao_devida_ct', (select coalesce(sum(a.valor_ct), 0)::bigint from public.ajuste_cota a
          where a.bolao_id = b.id and a.tipo = 'devolucao_jogo_nao_registrado' and a.estado <> 'cancelado'),
        'devolucao_registrada_ct', (select coalesce(sum(a.valor_devolvido_ct), 0)::bigint from public.ajuste_cota a
          where a.bolao_id = b.id and a.tipo = 'devolucao_jogo_nao_registrado' and a.estado <> 'cancelado')))),
    (6, v_foto_em, pg_catalog.jsonb_build_object('marco', 'fotos', 'em', v_foto_em, 'dados', v_fotos_contagens)),
    (7, v_resultado.aplicado_em, pg_catalog.jsonb_build_object('marco', 'sorteio', 'em', v_resultado.aplicado_em,
      'dados', pg_catalog.jsonb_build_object('estado_resultado', v_resultado.estado))),
    (8, r.confirmado_em, pg_catalog.jsonb_build_object('marco', 'rateio', 'em', r.confirmado_em,
      'dados', pg_catalog.jsonb_build_object('recebido_ct', r.recebido_ct, 'diferenca_ct', r.diferenca_ct,
        'justificativa', case when r.justificativa is not null then 'Justificativa informada pelo organizador' end)))
  ) marcos(ordem, em, marco) where em is not null;

  return pg_catalog.jsonb_build_object('estado_bolao', b.estado, 'linha_do_tempo', v_linha, 'fotos', v_fotos,
    'pode_cobrar_fotos', not v_original and v_foto_em is null and l.id is not null
      and b.estado in ('montado', 'registrado')
      and coalesce(v_agora >= interno.cfg_instante(public.config_vigente(b.id), 'aviso_registro_desde'), false)
      and (interno.tem_papel(b.id, array['coorganizador']) or exists (
        select 1 from public.cota_elegivel ce join public.participante p on p.id = ce.titular_id
        where ce.fechamento_id = f.id and p.perfil_id = v_perfil)),
    'alertas', pg_catalog.jsonb_build_object('registro_nao_declarado', b.registro_nao_declarado_em is not null,
      'rateio_atrasado', coalesce(b.estado = 'sorteado' and r.id is null and v_resultado.estado = 'oficial'
        and v_agora >= v_resultado.aplicado_em + v_prazo
        and interno.contagens_premio(b.id, v_resultado.id) <> '{"sena":0,"quina":0,"quadra":0}'::jsonb, false),
      'repasses_atrasados', (select count(*) from public.premio_participante pp
        where pp.rateio_id = r.id and pp.estado = 'a_pagar' and v_agora > r.confirmado_em + v_prazo),
      'cancelado_motivo', case when b.cancelado_motivo in ('conta_excluida', 'rascunho_expirado') then b.cancelado_motivo
        when b.cancelado_motivo is not null then 'cancelado_pelo_organizador' end));
end;
$$;

create function public.ler_transparencia(p_bolao_id uuid)
returns jsonb
language sql stable security definer
set search_path = ''
as $$
  select interno.transparencia_base(p_bolao_id);
$$;

revoke execute on function interno.transparencia_base(uuid), public.ler_transparencia(uuid)
  from public, anon, authenticated;
grant execute on function public.ler_transparencia(uuid) to authenticated, anon;
-- A chamada anônima é permitida para devolver o mesmo sem_permissao de um não membro.
comment on function public.ler_transparencia(uuid) is 'rpc:anon';


create or replace function public.ler_cobertura_fotos(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_perfil uuid;
  v_bolao public.bolao;
  v_concurso public.concurso;
  v_config public.config_loteria;
  v_lista public.lista_jogos;
  v_eh_gestor boolean;
  v_eh_cobrador boolean;
  v_sem_foto int[];
  v_jogos_total int;
  v_jogos_json jsonb;
  v_fotos_json jsonb;
  v_agora timestamptz := interno.agora();
  v_janela text;
  v_ja_cobrou boolean;
  v_pode_enviar boolean;
  v_pode_cobrar boolean;
  v_limite timestamptz;
  v_sorteio timestamptz;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador', 'participante']);
  v_perfil := interno.perfil_atual();

  select l.* into v_lista
    from public.lista_jogos l
   where l.bolao_id = p_bolao_id and l.selada_em is not null;
  if not found then
    perform interno.falhar('lista_nao_selada');
  end if;

  select b.* into v_bolao from public.bolao b where b.id = p_bolao_id;
  select c.* into v_concurso from public.concurso c where c.id = v_bolao.concurso_id;
  v_config := public.config_vigente(p_bolao_id);

  v_limite := interno.cfg_instante(v_config, 'limite_registro');
  v_sorteio := coalesce(v_concurso.sorteio_real_em, v_concurso.sorteio_previsto_em);

  v_eh_gestor := interno.tem_papel(p_bolao_id, array['organizador', 'coorganizador']);
  v_sem_foto := interno.jogos_sem_foto(p_bolao_id);

  select pg_catalog.count(*)::int,
         coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
           'jogo_id', j.id,
           'ordem', j.ordem,
           'coberto', exists (select 1 from public.bilhete_jogo bj where bj.jogo_id = j.id)
         ) order by j.ordem), '[]'::jsonb)
    into v_jogos_total, v_jogos_json
    from public.jogo j
    left join interno.registro_vigente rv on rv.jogo_id = j.id
   where j.lista_id = v_lista.id
     and coalesce(rv.status, 'pendente') <> 'nao_registrado';

  v_pode_enviar := v_eh_gestor
    and v_bolao.estado in ('montado', 'registrado', 'sorteado', 'rateado', 'encerrado');

  v_eh_cobrador := interno.tem_papel(p_bolao_id, array['coorganizador'])
    or exists (
      select 1
        from public.cota_elegivel ce
        join public.participante p on p.id = ce.titular_id
       where ce.fechamento_id = v_lista.fechamento_id
         and p.perfil_id = v_perfil
    );

  v_janela := pg_catalog.to_char(v_agora at time zone v_concurso.fuso, 'YYYYMMDDHH24');
  v_ja_cobrou := exists (
    select 1
      from public.comando_idempotente ci
     where ci.ator_ref = v_perfil
       and ci.escopo = 'cobrar_fotos'
       and ci.chave = 'fotos:' || p_bolao_id::text || ':' || v_perfil::text || ':' || v_janela
  );

  v_pode_cobrar := v_eh_cobrador
    and v_bolao.estado in ('montado', 'registrado')
    and pg_catalog.cardinality(v_sem_foto) > 0
    and not v_ja_cobrou;

  select coalesce(pg_catalog.jsonb_agg((
           pg_catalog.jsonb_build_object(
             'bilhete_id', b.id,
             'recebido_em', interno.instante_utc(b.recebido_em),
             'classificacao', b.classificacao,
             'origem', b.origem_captura,
             'jogos', coalesce((
               select pg_catalog.array_agg(j.ordem order by j.ordem)
                 from public.bilhete_jogo bj
                 join public.jogo j on j.id = bj.jogo_id
                where bj.bilhete_id = b.id
             ), '{}'::int[]),
             'caminho_publico', ar.storage_key,
             'hash_hex', pg_catalog.encode(b.hash_original, 'hex'),
             'carimbo', coalesce(ct_dir.estado, ct_seq.estado, 'pendente')
           ) || case
                  when interno.tem_papel(p_bolao_id, array['organizador']) then pg_catalog.jsonb_build_object('caminho_original', ao.storage_key)
                  else '{}'::jsonb
                end
         ) order by b.recebido_em desc, b.evento_seq desc), '[]'::jsonb)
    into v_fotos_json
    from public.bilhete b
    join public.arquivo ar on ar.id = b.arquivo_redigido_id
    join public.arquivo ao on ao.id = b.arquivo_original_id
    left join public.carimbo_tempo ct_dir on ct_dir.id = b.carimbo_id
    left join public.carimbo_tempo ct_seq on ct_seq.bolao_id = b.bolao_id and ct_seq.seq = b.evento_seq
   where b.bolao_id = p_bolao_id;

  return pg_catalog.jsonb_build_object(
    'jogos_total', v_jogos_total,
    'jogos_cobertos', v_jogos_total - pg_catalog.cardinality(v_sem_foto),
    'jogos_sem_foto', v_sem_foto,
    'limite_registro', interno.instante_utc(v_limite),
    'sorteio_previsto_em', interno.instante_utc(v_sorteio),
    'pode_enviar', v_pode_enviar,
    'pode_cobrar', v_pode_cobrar,
    'jogos', v_jogos_json,
    'fotos', v_fotos_json
  );
end;
$$;
