create function interno.caixa_bolao(p_bolao_id uuid)
returns jsonb
language sql stable
set search_path = ''
as $$
  with fechamento as (
    select * from public.fechamento f where f.bolao_id = p_bolao_id
  ), lista as (
    select * from public.lista_jogos l where l.bolao_id = p_bolao_id and l.selada_em is not null
  ), registrado as (
    select coalesce(sum(coalesce(rj.custo_real_ct, j.custo_ct)), 0)::bigint as custo_ct,
           max(rj.declarado_em) as em
    from lista l join public.jogo j on j.lista_id = l.id
    join interno.registro_vigente rv on rv.jogo_id = j.id and rv.status in ('registrado', 'corrigido')
    join public.registro_jogo rj on rj.jogo_id = j.id and rj.versao = rv.versao
  ), devolucoes as (
    select coalesce(sum(a.valor_ct), 0)::bigint as devido_ct,
           coalesce(sum(a.valor_devolvido_ct), 0)::bigint as registrado_ct, count(*) as itens,
           min(a.criado_em) as devido_em, max(a.atualizado_em) filter (where a.valor_devolvido_ct > 0) as registrado_em
    from public.ajuste_cota a
    where a.bolao_id = p_bolao_id and a.estado <> 'cancelado'
      and a.tipo in ('desistencia', 'fora_do_jogo', 'verificacao', 'excesso', 'duplicidade', 'cancelamento',
        'nao_registrado', 'devolucao_fora_do_jogo', 'devolucao_cancelamento', 'devolucao_jogo_nao_registrado')
  ), rateio as (
    select * from public.rateio r where r.bolao_id = p_bolao_id and r.estado = 'confirmado'
  ), repasses as (
    select coalesce(sum(pp.valor_ct) filter (where pp.enviado_em is not null), 0)::bigint as repassado_ct,
           coalesce(sum(pp.valor_ct) filter (where pp.recebido_em is not null), 0)::bigint as confirmado_ct,
           coalesce(sum(pp.valor_ct) filter (where pp.estado = 'a_pagar'), 0)::bigint as a_pagar_ct,
           max(pp.enviado_em) as repassado_em, max(pp.recebido_em) as confirmado_em
    from rateio r join public.premio_participante pp on pp.rateio_id = r.id
  )
  select pg_catalog.jsonb_build_object(
    'entradas_ct', coalesce(f.total_pago_ct, 0), 'taxas_ct', coalesce(f.taxas_dedutiveis_ct, 0),
    'orcamento_ct', coalesce(f.orcamento_ct, 0), 'custo_planejado_ct', coalesce(l.custo_ct, 0),
    'custo_registrado_ct', j.custo_ct, 'sobra_ct', coalesce(l.sobra_ct, 0),
    'devolucoes', pg_catalog.jsonb_build_object('devido_ct', d.devido_ct, 'registrado_ct', d.registrado_ct, 'itens', d.itens),
    'premio', pg_catalog.jsonb_build_object('recebido_ct', coalesce(r.recebido_ct, 0),
      'repassado_ct', p.repassado_ct, 'confirmado_ct', p.confirmado_ct, 'a_pagar_ct', p.a_pagar_ct),
    'linhas', (select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'tipo', tipo, 'subtipo', subtipo, 'descricao', descricao, 'valor_ct', valor_ct, 'em', em
    ) order by ordem), '[]'::jsonb)
      from (values
        (1, 'entrada', 'confirmada', 'Entradas confirmadas', f.total_pago_ct, coalesce(f.finalizado_em, f.corte_em)),
        (2, 'taxa', 'dedutivel', 'Taxas dedutíveis', f.taxas_dedutiveis_ct, coalesce(f.finalizado_em, f.corte_em)),
        (3, 'custo', 'planejado', 'Custo dos jogos selados', l.custo_ct, l.selada_em),
        (4, 'custo', 'registrado', 'Custo dos jogos registrados', j.custo_ct, j.em),
        (5, 'devolucao', 'devida', 'Devoluções devidas', d.devido_ct, d.devido_em),
        (6, 'devolucao', 'registrada', 'Devoluções registradas', d.registrado_ct, d.registrado_em),
        (7, 'premio', 'recebido', 'Prêmio recebido', r.recebido_ct, r.confirmado_em),
        (8, 'repasse', 'a_pagar', 'Repasses a pagar', p.a_pagar_ct, r.confirmado_em),
        (9, 'repasse', 'enviado', 'Repasses enviados', p.repassado_ct, p.repassado_em),
        (10, 'repasse', 'recebido', 'Repasses confirmados pelos participantes', p.confirmado_ct, p.confirmado_em)
      ) linhas(ordem, tipo, subtipo, descricao, valor_ct, em)
      where em is not null and valor_ct is not null)
  )
  from registrado j cross join devolucoes d cross join repasses p
  left join fechamento f on true left join lista l on true left join rateio r on true;
$$;

revoke execute on function interno.caixa_bolao(uuid) from public, anon, authenticated;

create or replace function public.ler_transparencia(p_bolao_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v_transparencia jsonb := interno.transparencia_base(p_bolao_id);
begin
  return v_transparencia || pg_catalog.jsonb_build_object('caixa', interno.caixa_bolao(p_bolao_id));
end;
$$;
