-- F09.2: a folha lê a lista selada e a última marcação de cada jogo.
create function public.ler_folha_registro(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_bolao public.bolao;
  v_lista public.lista_jogos;
  v_config public.config_loteria;
  v_concurso public.concurso;
  v_organizador text;
  v_por_volante int;
  v_jogos jsonb;
  v_total int;
  v_registrados int;
  v_nao_registrados int;
  v_esperado_ct bigint;
  v_pode_editar boolean;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador']);

  select l.* into v_lista from public.lista_jogos l
   where l.bolao_id = p_bolao_id and l.selada_em is not null;
  if not found then
    perform interno.falhar('lista_nao_selada');
  end if;

  select b.* into v_bolao from public.bolao b where b.id = p_bolao_id;
  select c.* into v_concurso from public.concurso c where c.id = v_bolao.concurso_id;
  select coalesce(nullif(pg_catalog.btrim(p.nome), ''), nullif(pg_catalog.btrim(p.nome_curto), ''), 'Organizador')
    into v_organizador from public.perfil p where p.id = v_bolao.organizador_id;
  v_config := public.config_vigente(p_bolao_id);
  v_por_volante := (v_config.limites_canal #>> '{loterica,jogos_por_volante}')::int;
  if v_por_volante is null or v_por_volante < 1 then
    perform interno.falhar('config_indisponivel');
  end if;

  select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
           'jogo_id', j.id,
           'ordem', j.ordem,
           'volante', (j.ordem - 1) / v_por_volante + 1,
           'dezenas', j.dezenas,
           'custo_ct', j.custo_ct,
           'status', coalesce(r.status, 'pendente'),
           'dezenas_reais', case when r.status = 'corrigido' then r.dezenas_efetivas end,
           'custo_real_ct', g.custo_real_ct,
           'versao', r.versao
         ) order by j.ordem),
         pg_catalog.count(*),
         pg_catalog.count(*) filter (where r.status in ('registrado', 'corrigido')),
         pg_catalog.count(*) filter (where r.status = 'nao_registrado'),
         pg_catalog.sum(j.custo_ct)
    into v_jogos, v_total, v_registrados, v_nao_registrados, v_esperado_ct
    from public.jogo j
    left join interno.registro_vigente r on r.jogo_id = j.id
    left join public.registro_jogo g on g.jogo_id = j.id and g.versao = r.versao
   where j.lista_id = v_lista.id;

  v_pode_editar := interno.tem_papel(p_bolao_id, array['organizador']);
  return pg_catalog.jsonb_build_object(
    'bolao_id', p_bolao_id,
    'nome_bolao', v_bolao.nome,
    'organizador_nome', v_organizador,
    'concurso', v_concurso.numero,
    'fuso', v_concurso.fuso,
    'estado', v_bolao.estado,
    'codigo_publico', v_lista.codigo_publico,
    'selada_em', interno.instante_utc(v_lista.selada_em),
    'jogos_por_volante', v_por_volante,
    'limite_registro', interno.instante_utc(least(
      interno.cfg_instante(v_config, 'limite_registro'), v_concurso.encerra_apostas_em)),
    'sorteio_previsto_em', interno.instante_utc(v_concurso.sorteio_previsto_em),
    'esperado_ct', coalesce(v_esperado_ct, 0),
    'preco_base_ct', v_config.preco_base_ct,
    'total_jogos', v_total,
    'registrados', v_registrados,
    'nao_registrados', v_nao_registrados,
    'pode_editar', v_pode_editar,
    'jogos', coalesce(v_jogos, '[]'::jsonb)
  ) || case when v_pode_editar then pg_catalog.jsonb_build_object('cotas_elegiveis',
    array(select c.numero from public.cota_elegivel c
      where c.fechamento_id = v_lista.fechamento_id order by c.numero)
  ) else '{}'::jsonb end;
end;
$$;

comment on function public.ler_folha_registro(uuid) is 'rpc:autenticado';
revoke execute on function public.ler_folha_registro(uuid) from public, anon, authenticated;
grant execute on function public.ler_folha_registro(uuid) to authenticated;
