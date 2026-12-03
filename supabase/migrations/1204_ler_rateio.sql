-- A projeção do próprio prêmio lê só a máscara, sem decifrar a chave.
alter table public.participante_privado add column pix_premio_mascara text;

create function interno.divisao_rateio(p_rateio_id uuid)
returns jsonb
language sql stable
set search_path = ''
as $$
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'nome_curto', x.nome_curto, 'cotas', x.cotas, 'valor_ct', x.valor_ct
  ) order by x.primeira), '[]'::jsonb)
  from (
    select p.nome_curto, pg_catalog.count(*) as cotas, pg_catalog.sum(pc.valor_ct) as valor_ct,
      pg_catalog.min(pc.cota_numero) as primeira
    from public.premio_cota pc join public.participante p on p.id = pc.titular_id
    where pc.rateio_id = p_rateio_id
    group by p.id, p.nome_curto
  ) x;
$$;

create function public.ler_rateio(p_bolao_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  b public.bolao;
  cfg public.config_loteria;
  c public.concurso;
  res public.resultado;
  r public.rateio;
  v_perfil uuid;
  v_meu jsonb;
  v_faixas jsonb := '[]'::jsonb;
  v_cotas int := 0;
  v_dias int;
  v_org boolean;
  v_premiado boolean := false;
  v_atraso_rateio boolean := false;
  v_resumo jsonb;
  v_previa jsonb;
  v_co text;
  v_apostado bigint;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador','coorganizador','participante']);
  select * into b from public.bolao where id = p_bolao_id;
  select * into c from public.concurso where id = b.concurso_id;
  cfg := public.config_vigente(b.id);
  v_dias := coalesce((cfg.politicas_prazo ->> 'prazo_repasse_dias')::int, 5);
  v_perfil := interno.perfil_atual();
  v_org := v_perfil = b.organizador_id;

  if b.registro_nao_declarado_em is null then
    select * into res from public.resultado where concurso_id = b.concurso_id and estado = 'oficial';
    select * into r from public.rateio
      where bolao_id = b.id and (estado = 'confirmado' or (estado = 'estimado' and resultado_id = res.id))
      order by case when estado = 'confirmado' then 0 else 1 end limit 1;
    if r.estado = 'confirmado' then
      select rr.* into res from public.resultado rr where rr.id = r.resultado_id;
    end if;

    select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'faixa', f.key, 'quantidade', f.value::bigint,
      'valor_unitario_ct', res.faixas -> f.key -> 'valor_ct', 'base', res.faixas -> f.key -> 'base'
    ) order by case f.key when 'sena' then 0 when 'quina' then 1 else 2 end), '[]'::jsonb)
    into v_faixas from pg_catalog.jsonb_each_text(interno.contagens_premio(b.id, res.id)) f
    where f.value::bigint > 0;
    v_premiado := v_faixas <> '[]'::jsonb;
    if b.estado = 'sorteado' and v_premiado then
      select interno.agora() > a.aplicado_em + pg_catalog.make_interval(days => v_dias)
      into v_atraso_rateio from public.resultado_aplicacao a
      where a.bolao_id = b.id and a.resultado_id = res.id and a.estado = 'oficial';
      if v_org then
        select pg_catalog.jsonb_build_object(
          'rateio_id', rf.id, 'por_participante', interno.divisao_rateio(rf.id)
        ) into v_previa from public.rateio rf
        where rf.bolao_id = b.id and rf.resultado_id = res.id and rf.estado = 'calculado';
      end if;
    end if;

    select coalesce(pg_catalog.sum(coalesce(rj.custo_real_ct, j.custo_ct)), 0)::bigint
    into v_apostado from public.lista_jogos l join public.jogo j on j.lista_id = l.id
    join interno.registro_vigente rv on rv.jogo_id = j.id and rv.status in ('registrado','corrigido')
    join public.registro_jogo rj on rj.jogo_id = rv.jogo_id and rj.versao = rv.versao
    where l.bolao_id = b.id and l.selada_em is not null;

    if r.estado = 'confirmado' then
      select pg_catalog.count(*) into v_cotas from public.premio_cota where rateio_id = r.id;
      select pg_catalog.jsonb_build_object(
        'confirmados', pg_catalog.count(*) filter (where pp.estado = 'recebido'),
        'nao_confirmados', pg_catalog.count(*) filter (where pp.nao_confirmado_pelo_participante),
        'total', pg_catalog.count(*)
      ) into v_resumo
      from public.premio_cota pc join public.premio_participante pp
        on pp.rateio_id = pc.rateio_id and pp.participante_id = pc.titular_id
      where pc.rateio_id = r.id;
    else
      select pg_catalog.jsonb_array_length(interno.cotas_do_rateio(f.id))
      into v_cotas from public.fechamento f where f.bolao_id = b.id;
    end if;

    select pg_catalog.jsonb_build_object(
      'premio_participante_id', pp.id, 'valor_ct', pg_catalog.sum(pc.valor_ct),
      'cotas', pg_catalog.count(*), 'estado', coalesce(pp.estado, 'estimado'),
      'enviado_em', pp.enviado_em, 'recebido_em', pp.recebido_em,
      'comprovante_id', pp.comprovante_id, 'chave_mascara', priv.pix_premio_mascara,
      'atrasado', coalesce(pp.estado = 'a_pagar' and interno.agora() >
        r.confirmado_em + pg_catalog.make_interval(days => v_dias), false),
      'nao_confirmado_pelo_participante', coalesce(pp.nao_confirmado_pelo_participante, false)
    ) into v_meu
    from public.premio_cota pc
    join public.participante p on p.id = pc.titular_id
    left join public.participante_privado priv on priv.participante_id = p.id
    left join public.premio_participante pp on pp.rateio_id = pc.rateio_id and pp.participante_id = p.id
    where pc.rateio_id = r.id and p.perfil_id = v_perfil
    group by pp.id, priv.pix_premio_mascara;

    select coalesce(p.nome_curto, per.nome_curto) into v_co
    from public.bolao_papel bp join public.perfil per on per.id = bp.perfil_id
    left join public.participante p on p.perfil_id = bp.perfil_id and p.bolao_id = bp.bolao_id
    where bp.bolao_id = b.id and bp.papel = 'coorganizador' and bp.ativo;
  end if;

  return pg_catalog.jsonb_build_object(
    'estagio', case when r.estado = 'confirmado' then 'recebido'
      when not r.estimativa_incompleta then 'oficial' else 'estimado' end,
    'bloqueio', case when b.registro_nao_declarado_em is not null then 'registro_nao_declarado' end,
    'faixas_premiadas', v_faixas, 'premiado', v_premiado, 'estado_bolao', b.estado,
    'bruto_ct', r.bruto_ct, 'ir_ct', r.ir_ct, 'liquido_est_ct', r.liquido_est_ct,
    'estimativa_incompleta', coalesce(r.estimativa_incompleta, v_premiado),
    'recebido_ct', r.recebido_ct, 'diferenca_ct', r.diferenca_ct,
    'justificativa', r.justificativa, 'comprovante_id', r.comprovante_id,
    'cotas_elegiveis', coalesce(v_cotas, 0), 'custo_registrado_ct', coalesce(v_apostado, 0),
    'regra', 'centavos pelo maior resto, desempate pelo número da cota',
    'por_participante', interno.divisao_rateio(r.id), 'meu_premio', v_meu,
    'guia_premio_alto', coalesce(greatest(r.bruto_ct, r.recebido_ct) > cfg.limite_resgate_ct, false),
    'resgate_ate', (c.sorteio_previsto_em at time zone c.fuso)::date + cfg.prazo_resgate_dias,
    'confirmado_em', r.confirmado_em, 'dias_para_atraso', v_dias,
    'eh_organizador', v_org, 'aliquota_ir_bp', cfg.aliquota_ir_bp, 'resumo_repasses', v_resumo,
    'coorganizador_nome', v_co, 'atraso_rateio', coalesce(v_atraso_rateio, false), 'previa_final', v_previa
  );
end;
$$;

comment on function public.ler_rateio(uuid) is 'rpc:autenticado';
revoke execute on function interno.divisao_rateio(uuid), public.ler_rateio(uuid) from public, anon, authenticated;
grant execute on function public.ler_rateio(uuid) to authenticated;
