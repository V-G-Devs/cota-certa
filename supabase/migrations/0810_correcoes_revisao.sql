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

-- 2) Os jobs de fechar e de finalizar não falham em silêncio: o bolão com erro não derruba os
--    demais, mas a equipe recebe alerta_montado (F15.2, idempotente por bolão e tipo) com o código.
create or replace function interno.fechar_vencidos()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  v_n int := 0;
begin
  for r in
    select b.id
      from public.bolao b
     where b.estado = 'aberto'
       and b.fecha_em is not null
       and b.fecha_em <= interno.agora()
     order by b.fecha_em, b.id
  loop
    begin
      perform interno.fechar_bolao_servico(r.id);
      v_n := v_n + 1;
    exception when others then
      perform interno.abrir_ocorrencia_sistema(
        r.id,
        'alerta_montado',
        'critica',
        pg_catalog.jsonb_build_object('motivo', 'erro_fechamento', 'erro', sqlerrm)
      );
    end;
  end loop;
  return v_n;
end;
$$;

create or replace function interno.finalizar_vencidas()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  v_n int := 0;
begin
  for r in
    select b.id
      from public.bolao b
      join public.fechamento f on f.bolao_id = b.id
     where b.estado = 'fechado'
       and f.finalizado_em is null
       and b.conciliacao_ate is not null
       and b.conciliacao_ate <= interno.agora()
     order by b.conciliacao_ate, b.id
  loop
    begin
      perform interno.finalizar_conciliacao(r.id);
      v_n := v_n + 1;
    exception when others then
      perform interno.abrir_ocorrencia_sistema(
        r.id,
        'alerta_montado',
        'critica',
        pg_catalog.jsonb_build_object('motivo', 'erro_finalizacao', 'erro', sqlerrm)
      );
    end;
  end loop;
  return v_n;
end;
$$;

-- 3) O selo confere a semente com o compromisso antes de revelá-la (D-13.12). A Edge confere antes
--    de montar; o banco confere de novo onde a semente é revelada, na mesma transação do hash.
create or replace function interno.selar(p_bolao_id uuid, p_lista_id uuid, p_origem text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_fech public.fechamento;
  v_selada public.lista_jogos;
  v_ultima public.lista_jogos;
  v_qtd_jogos int;
  v_selada_em timestamptz;
  v_canonico text;
  v_hash bytea;
  v_codigo text;
  v_semente bytea;
  v_ator uuid := null;
begin
  if p_origem is null or p_origem not in ('manual', 'automatico') then
    perform interno.falhar('campo_invalido');
  end if;

  b := public.travar_bolao(p_bolao_id);

  -- Idempotência (Review Focus 1): se já existe lista selada, devolve o mesmo resultado sem novo evento.
  select l.* into v_selada
    from public.lista_jogos l
   where l.bolao_id = p_bolao_id and l.selada_em is not null
   limit 1;
  if found then
    return pg_catalog.jsonb_build_object(
      'lista_id', v_selada.id,
      'hash', pg_catalog.encode(v_selada.hash, 'hex'),
      'codigo_publico', v_selada.codigo_publico,
      'selada_em', interno.instante_utc(v_selada.selada_em),
      'origem', v_selada.origem_selo
    );
  end if;

  if b.estado <> 'fechado' then
    perform interno.falhar('estado_invalido');
  end if;

  select f.* into v_fech
    from public.fechamento f
   where f.bolao_id = p_bolao_id;
  if not found then
    perform interno.falhar('estado_invalido');
  end if;

  if v_fech.finalizado_em is null then
    perform interno.falhar('conciliacao_em_andamento');
  end if;

  select l.* into v_ultima
    from public.lista_jogos l
   where l.bolao_id = p_bolao_id
     and l.base = 'final'
     and l.base_hash = v_fech.base_final_hash
   order by l.versao desc
   limit 1;
  if not found then
    perform interno.falhar('candidata_final_pendente');
  end if;

  if p_lista_id is distinct from v_ultima.id then
    perform interno.falhar('candidata_desatualizada');
  end if;

  select pg_catalog.count(*)::int into v_qtd_jogos
    from public.jogo j
   where j.lista_id = v_ultima.id;

  if v_qtd_jogos = 0 then
    perform interno.falhar('sem_jogos_para_selar');
  end if;

  perform interno.verificar_passe_no_selo(p_bolao_id, p_origem);

  v_selada_em := pg_catalog.date_trunc('second', interno.agora());
  v_canonico := interno.canonico_lista_v1(v_ultima.id, v_selada_em);
  v_hash := extensions.digest(pg_catalog.convert_to(v_canonico, 'UTF8'), 'sha256');
  v_codigo := interno.codigo_publico(v_hash);
  v_semente := interno.semente_do_bolao(p_bolao_id);
  -- A semente revelada tem de bater com o compromisso publicado na publicação (D-13.12).
  if interno.compromisso_semente(p_bolao_id, v_semente) is distinct from b.compromisso_semente then
    perform interno.falhar('semente_nao_confere');
  end if;

  -- Único UPDATE permitido em lista_jogos pelo trigger de imutabilidade (selada_em: null -> preenchido).
  update public.lista_jogos l
     set selada_em = v_selada_em,
         origem_selo = p_origem,
         lista_canonica = v_canonico,
         hash = v_hash,
         codigo_publico = v_codigo,
         semente_revelada = v_semente
   where l.id = v_ultima.id;

  update public.bolao
     set estado = 'montado'
   where id = p_bolao_id;

  if p_origem = 'manual' and auth.uid() is not null then
    select p.id into v_ator from public.perfil p where p.auth_id = auth.uid();
  end if;

  perform public.registrar_evento(
    p_bolao_id,
    'lista_selada',
    v_ator,
    pg_catalog.jsonb_build_object(
      'hash', pg_catalog.encode(v_hash, 'hex'),
      'codigo_publico', v_codigo,
      'selada_em', interno.instante_utc(v_selada_em),
      'origem', p_origem,
      'jogos', v_qtd_jogos,
      'custo_ct', v_ultima.custo_ct,
      'semente_hex', pg_catalog.encode(v_semente, 'hex')
    )
  );

  perform interno.enfileirar_aviso_membros(
    p_bolao_id,
    'jogos_selados',
    'lista:' || v_ultima.id::text || ':selada',
    pg_catalog.jsonb_build_object('jogos', v_qtd_jogos, 'codigo_publico', v_codigo),
    array['participante', 'coorganizador', 'organizador']
  );

  perform realtime.send(
    pg_catalog.jsonb_build_object('versao', v_ultima.versao, 'selada', true),
    'fechamento',
    'bolao:' || p_bolao_id::text,
    true
  );

  return pg_catalog.jsonb_build_object(
    'lista_id', v_ultima.id,
    'hash', pg_catalog.encode(v_hash, 'hex'),
    'codigo_publico', v_codigo,
    'selada_em', interno.instante_utc(v_selada_em),
    'origem', p_origem
  );
end;
$$;
