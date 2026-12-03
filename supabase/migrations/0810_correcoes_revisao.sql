-- F08 (revisão): correções do revisor sobre a F08.

-- 1) A montagem usa o ranking vinculado no fechamento (entrada_canonica / entrada_hash, D-13.12),
--    não o ranking "ao vivo": confirmar pagamento durante as 2 h não pode mudar os votos que a
--    candidata (provisória ou final) usa, senão o entrada_hash publicado não reproduz a lista selada.
--    Formato e ordem de transporte iguais aos de interno.ranking_sugestoes (votos desc, dezena asc).
create function interno.ranking_congelado(p_bolao_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object('dezena', (par ->> 0)::int, 'votos', (par ->> 1)::int)
      order by (par ->> 1)::int desc, (par ->> 0)::int asc
    ),
    '[]'::jsonb
  )
  from public.fechamento f
  cross join lateral pg_catalog.jsonb_array_elements(f.entrada_canonica::jsonb -> 'ranking') as par
  where f.bolao_id = p_bolao_id;
$$;

create or replace function interno.ler_entrada_montagem(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_fech public.fechamento;
  v_cfg public.config_loteria;
  v_base text;
  v_base_hash bytea;
  v_orcamento_ct bigint;
  v_semente bytea;
  v_am jsonb;
begin
  select x.* into b from public.bolao x where x.id = p_bolao_id;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;
  if b.estado <> 'fechado' then
    perform interno.falhar('estado_invalido');
  end if;

  select f.* into v_fech from public.fechamento f where f.bolao_id = p_bolao_id;
  if not found then
    perform interno.falhar('estado_invalido');
  end if;

  if v_fech.finalizado_em is not null then
    v_base := 'final';
    v_base_hash := v_fech.base_final_hash;
    v_orcamento_ct := v_fech.orcamento_ct;
  else
    v_base := 'provisoria';
    v_base_hash := interno.hash_base(p_bolao_id);
    select coalesce(pg_catalog.sum(ba.valor_ct), 0)::bigint
      into v_orcamento_ct
      from interno.base_atual(p_bolao_id) ba;
  end if;

  v_cfg := public.config_vigente(p_bolao_id);
  v_am := v_cfg.limites_canal -> 'amigos';
  v_semente := interno.semente_do_bolao(p_bolao_id);

  return pg_catalog.jsonb_build_object(
    'bolao_id', b.id,
    'base', v_base,
    'base_hash', pg_catalog.encode(v_base_hash, 'hex'),
    'semente_hex', pg_catalog.encode(v_semente, 'hex'),
    'compromisso_hex', pg_catalog.encode(b.compromisso_semente, 'hex'),
    'formato', b.formato,
    'modo_numeros', b.modo_numeros,
    'orcamento_ct', v_orcamento_ct,
    'preco_base_ct', v_cfg.preco_base_ct,
    'universo', v_cfg.universo,
    'dezenas_max', (v_am ->> 'dezenas_max')::int,
    'limites_canal', v_cfg.limites_canal,
    'ranking', interno.ranking_congelado(p_bolao_id),
    'jogos_manuais', '[]'::jsonb,
    'algoritmo_versao', v_fech.algoritmo_versao
  );
end;
$$;

revoke execute on function interno.ranking_congelado(uuid) from public, anon, authenticated;
grant execute on function interno.ranking_congelado(uuid) to service_role;
