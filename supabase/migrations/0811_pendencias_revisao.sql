-- F08 (revisão, segunda rodada): pendências deixadas em aberto no PR #14.

-- 1) O prazo das sugestões usa o relógio do servidor `interno.agora()`, o mesmo do fechamento.
--    Antes era now(): o job fechava pelo interno.agora() e a sugestão aceitava pelo now().
create or replace function public.ler_resumo_sugestoes(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_perfil uuid;
  v_part_id uuid;
  v_tem_cota_paga boolean := false;
  v_pessoas int := 0;
  v_total_dezenas int := 0;
  v_minha jsonb := null;
  v_posso_sugerir boolean := false;
  v_res jsonb;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador', 'participante']);
  v_perfil := interno.perfil_atual();

  select x.* into b from public.bolao x where x.id = p_bolao_id;

  select pg_catalog.count(*)::int,
         coalesce(pg_catalog.sum(pg_catalog.array_length(s.dezenas, 1)), 0)::int
    into v_pessoas, v_total_dezenas
    from public.sugestao s
   where s.bolao_id = b.id
     and not s.surpresinha
     and s.dezenas is not null
     and exists (
       select 1
         from public.cota c
        where c.bolao_id = b.id
          and c.titular_id = s.participante_id
          and interno.cota_vale_no_jogo(c)
     );

  select pa.id into v_part_id
    from public.participante pa
   where pa.bolao_id = b.id
     and pa.perfil_id = v_perfil;

  v_tem_cota_paga := v_part_id is not null and exists (
    select 1
      from public.cota c
     where c.bolao_id = b.id
       and c.titular_id = v_part_id
       and interno.cota_vale_no_jogo(c)
  );

  if v_tem_cota_paga then
    select pg_catalog.jsonb_build_object(
             'dezenas', case when s.dezenas is null then null else pg_catalog.to_jsonb(s.dezenas) end,
             'surpresinha', s.surpresinha,
             'atualizada_em', s.atualizada_em
           )
      into v_minha
      from public.sugestao s
     where s.bolao_id = b.id
       and s.participante_id = v_part_id;
  end if;

  v_posso_sugerir := v_tem_cota_paga
    and b.estado = 'aberto'
    and b.fecha_em is not null
    and interno.agora() < b.fecha_em
    and b.modo_numeros = 'sugestoes';

  v_res := pg_catalog.jsonb_build_object(
    'pessoas_que_sugeriram', v_pessoas,
    'total_dezenas', v_total_dezenas,
    'pode_alterar_ate', b.fecha_em,
    'modo', b.modo_numeros,
    'minha', v_minha,
    'posso_sugerir', v_posso_sugerir
  );

  if b.estado in ('fechado', 'montado', 'registrado', 'sorteado', 'rateado', 'encerrado') then
    v_res := v_res || pg_catalog.jsonb_build_object('ranking', interno.ranking_sugestoes(b.id));
  end if;

  return v_res;
end;
$$;

create or replace function public.salvar_sugestao(
  p_bolao_id uuid,
  p_dezenas smallint[] default null,
  p_surpresinha boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  b public.bolao;
  v_cfg public.config_loteria;
  v_part_id uuid;
  v_surpresinha boolean := coalesce(p_surpresinha, false);
  v_dezenas smallint[];
  v_atualizada_em timestamptz;
begin
  b := public.travar_bolao(p_bolao_id);
  perform interno.exigir_sem_suspensao(v_perfil, b.id);

  select pa.id into v_part_id
    from public.participante pa
   where pa.bolao_id = b.id
     and pa.perfil_id = v_perfil
     and exists (
       select 1
         from public.cota c
        where c.bolao_id = b.id
          and c.titular_id = pa.id
          and interno.cota_vale_no_jogo(c)
     );
  if v_part_id is null then
    perform interno.falhar('cota_nao_paga');
  end if;

  if b.modo_numeros is distinct from 'sugestoes' then
    perform interno.falhar('modo_sem_sugestoes');
  end if;

  if b.estado <> 'aberto' or b.fecha_em is null or interno.agora() >= b.fecha_em then
    perform interno.falhar('sugestoes_encerradas');
  end if;

  v_cfg := public.config_vigente(b.id);

  if v_surpresinha then
    v_dezenas := null;
  else
    if p_dezenas is null
       or pg_catalog.array_ndims(p_dezenas) is distinct from 1
       or pg_catalog.array_length(p_dezenas, 1) not between 1 and v_cfg.base
       or exists (
         select 1
           from pg_catalog.unnest(p_dezenas) as t(d)
          where d is null or d < 1 or d > v_cfg.universo
       ) then
      perform interno.falhar('dezenas_invalidas');
    end if;

    select pg_catalog.array_agg(distinct t.d order by t.d)
      into v_dezenas
      from pg_catalog.unnest(p_dezenas) as t(d);

    if pg_catalog.array_length(v_dezenas, 1) <> pg_catalog.array_length(p_dezenas, 1) then
      perform interno.falhar('dezenas_invalidas');
    end if;
  end if;

  insert into public.sugestao (bolao_id, participante_id, dezenas, surpresinha, atualizada_em)
  values (b.id, v_part_id, v_dezenas, v_surpresinha, pg_catalog.now())
  on conflict (bolao_id, participante_id) do update
    set dezenas = excluded.dezenas,
        surpresinha = excluded.surpresinha,
        atualizada_em = excluded.atualizada_em
  returning atualizada_em into v_atualizada_em;

  -- Evento sem dezenas nem ator_ref para não vazar quem sugeriu quando (03 Etapa 6, L-33).
  perform public.registrar_evento(b.id, 'sugestao_salva', null, '{}'::jsonb);

  return pg_catalog.jsonb_build_object(
    'dezenas', case when v_dezenas is null then null else pg_catalog.to_jsonb(v_dezenas) end,
    'surpresinha', v_surpresinha,
    'atualizada_em', v_atualizada_em,
    'pode_alterar_ate', b.fecha_em
  );
end;
$$;

-- 2) Cancelamento com Pix informado e ainda não confirmado (D-13.11): o dinheiro pode ter chegado.
--    O pagamento vira pendência de verificação do organizador (X14 depois do cancelamento); "Achei o
--    Pix" gera a devolução pendente em X15, "Não encontrei" marca nao_localizado. Pix divergente com
--    valor recebido vira devolução direto, com a mesma chave do corte (sem duplicar).
create or replace function public.cancelar_bolao(p_bolao_id uuid, p_motivo text, p_chave text)
returns public.bolao
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_perfil uuid;
  v_motivo text;
  v_escopo text;
  v_cotas_a_devolver int := 0;
  v_total_ct bigint := 0;
  v_ba record;
  v_reserva_id uuid;
  v_pag_id uuid;
  v_p record;
  v_qtd_verificacao int := 0;
  v_ajuste_id uuid;
begin
  b := public.travar_bolao(p_bolao_id);
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  v_perfil := interno.perfil_atual();

  v_motivo := pg_catalog.btrim(coalesce(p_motivo, ''));
  if pg_catalog.char_length(v_motivo) < 5 then
    perform interno.falhar('motivo_obrigatorio');
  end if;

  if p_chave is null or pg_catalog.char_length(p_chave) not between 8 and 200 then
    perform interno.falhar('chave_invalida');
  end if;

  v_escopo := 'cancelar_bolao:' || p_bolao_id::text;
  if not public.executar_idempotente(
    p_chave,
    v_escopo,
    pg_catalog.jsonb_build_object('bolao_id', p_bolao_id::text, 'motivo', v_motivo)
  ) then
    b.semente_cifrada := null;
    return b;
  end if;

  if b.estado = 'montado' then
    if interno.tem_aposta_registrada(p_bolao_id) then
      perform interno.falhar('cancelamento_com_aposta_registrada');
    end if;
  elsif b.estado not in ('rascunho', 'aberto', 'fechado') then
    perform interno.falhar('estado_invalido');
  end if;

  -- Congela config se estava em rascunho (bolao_config_congelada_check).
  update public.bolao x
     set estado = 'cancelado',
         cancelado_motivo = v_motivo,
         config_versao_id = coalesce(x.config_versao_id, (public.config_vigente(p_bolao_id)).id)
   where x.id = p_bolao_id
   returning * into b;

  -- Revoga convites ativos.
  update public.convite c
     set revogado_em = interno.agora()
   where c.bolao_id = p_bolao_id
     and c.revogado_em is null;

  -- Cancela entradas abertas na fila / pedidos de aprovação.
  update public.fila_entrada f
     set estado = 'cancelada',
         decidido_em = interno.agora()
   where f.bolao_id = p_bolao_id
     and f.estado in ('aguardando', 'ofertada');

  -- Uma devolução pendente por cota paga (Review Focus 5).
  for v_ba in
    select ba.cota_id, ba.numero, ba.titular_id, ba.valor_ct
      from interno.base_atual(p_bolao_id) ba
     order by ba.numero asc
  loop
    select c.reserva_id into v_reserva_id
      from public.cota c
     where c.id = v_ba.cota_id;

    select pc.pagamento_id into v_pag_id
      from public.pagamento_cota pc
     where pc.cota_id = v_ba.cota_id and pc.ativo
     limit 1;

    insert into public.ajuste_cota (
      bolao_id, reserva_id, cota_id, pagamento_id, tipo, valor_ct, estado,
      titular_origem_id, motivo, chave_fato
    )
    values (
      p_bolao_id, v_reserva_id, v_ba.cota_id, v_pag_id, 'devolucao_cancelamento', v_ba.valor_ct, 'pendente',
      v_ba.titular_id, v_motivo, 'cancelamento:' || v_ba.cota_id::text
    )
    on conflict (bolao_id, chave_fato) do nothing;

    perform public.registrar_evento(
      p_bolao_id,
      'devolucao_pendente',
      v_perfil,
      pg_catalog.jsonb_build_object(
        'cota_id', v_ba.cota_id,
        'tipo', 'devolucao_cancelamento',
        'valor_ct', v_ba.valor_ct
      )
    );

    v_cotas_a_devolver := v_cotas_a_devolver + 1;
    v_total_ct := v_total_ct + v_ba.valor_ct;
  end loop;

  -- Pix informado e ainda não confirmado: o dinheiro pode ter chegado (D-13.11). Vira pendência de
  -- verificação do organizador; se ele achar no extrato ("Achei o Pix"), nasce a devolução em X15.
  for v_p in
    select p.id
      from public.pagamento p
     where p.bolao_id = p_bolao_id
       and p.estado in ('informado', 'verificando')
     order by p.id
  loop
    update public.pagamento p
       set estado = 'verificacao_pendente'
     where p.id = v_p.id;

    perform public.registrar_evento(
      p_bolao_id,
      'verificacao_pendente_aberta',
      v_perfil,
      pg_catalog.jsonb_build_object('pagamento_id', v_p.id)
    );
    v_qtd_verificacao := v_qtd_verificacao + 1;
  end loop;

  -- Pix divergente com valor recebido e sem cota paga: o valor chegou, devolve. Mesma chave do corte
  -- (finalizar_conciliacao), então não duplica a devolução que o corte já tenha criado.
  for v_p in
    select p.id, p.reserva_id, p.valor_recebido_ct, r.participante_id
      from public.pagamento p
      join public.reserva r on r.id = p.reserva_id
     where p.bolao_id = p_bolao_id
       and p.estado = 'divergente'
       and coalesce(p.valor_recebido_ct, 0) > 0
       and not exists (
         select 1 from public.cota c
          where c.reserva_id = p.reserva_id and c.estado = 'paga'
       )
     order by p.id
  loop
    v_ajuste_id := null;
    insert into public.ajuste_cota (
      bolao_id, reserva_id, pagamento_id, tipo, valor_ct, estado,
      titular_origem_id, motivo, chave_fato
    )
    values (
      p_bolao_id, v_p.reserva_id, v_p.id, 'devolucao_fora_do_jogo', v_p.valor_recebido_ct, 'pendente',
      v_p.participante_id, v_motivo, 'devolucao_fora_do_jogo:' || v_p.id::text
    )
    on conflict (bolao_id, chave_fato) do nothing
    returning id into v_ajuste_id;

    if v_ajuste_id is not null then
      perform public.registrar_evento(
        p_bolao_id,
        'devolucao_pendente',
        v_perfil,
        pg_catalog.jsonb_build_object(
          'pagamento_id', v_p.id,
          'tipo', 'devolucao_fora_do_jogo',
          'valor_ct', v_p.valor_recebido_ct
        )
      );
    end if;
  end loop;

  if v_qtd_verificacao > 0 then
    perform interno.enfileirar_aviso(
      b.organizador_id,
      'verificacao_pendente',
      p_bolao_id,
      'bolao:' || p_bolao_id::text || ':verificacao:cancelamento',
      pg_catalog.jsonb_build_object('quantidade', v_qtd_verificacao)
    );
  end if;

  -- Cancela reservas ativas e pagamentos ainda em aberto (não confirmados).
  update public.reserva r
     set estado = 'cancelada'
   where r.bolao_id = p_bolao_id
     and r.estado = 'ativa';

  update public.pagamento p
     set estado = 'cancelado'
   where p.bolao_id = p_bolao_id
     and p.estado in ('criado', 'aguardando');

  perform public.registrar_evento(
    p_bolao_id,
    'bolao_cancelado',
    v_perfil,
    pg_catalog.jsonb_build_object(
      'motivo', v_motivo,
      'cotas_a_devolver', v_cotas_a_devolver,
      'total_ct', v_total_ct
    )
  );

  perform interno.enfileirar_aviso_membros(
    p_bolao_id,
    'bolao_cancelado',
    'bolao:' || p_bolao_id::text || ':cancelado',
    pg_catalog.jsonb_build_object('motivo', v_motivo),
    array['participante', 'coorganizador']
  );

  perform interno.gravar_resultado_comando(
    p_chave,
    v_escopo,
    pg_catalog.jsonb_build_object('estado', 'cancelado', 'cotas_a_devolver', v_cotas_a_devolver)
  );

  b.semente_cifrada := null;
  return b;
end;
$$;


-- 3) Modo "Eu escolho os números" (D-13.1, plano F08.4 `jogos_manuais`). O organizador informa os
--    jogos na aba Manual da E02; a montagem completa a sobra com surpresinha (item 19). Os jogos
--    manuais entram no hash da base (só neste modo; nos outros o hash não muda): salvar nas 2 h pede
--    nova candidata. Depois do corte as cotas seguem congeladas em cota_elegivel e só a parte manual
--    do hash final muda (revisão na E02 até o selo).
create table public.jogo_manual (
  bolao_id uuid not null references public.bolao(id) on delete restrict,
  ordem int not null check (ordem >= 1),
  dezenas smallint[] not null,
  salvo_em timestamptz not null,
  primary key (bolao_id, ordem)
);

alter table public.jogo_manual enable row level security;
revoke all on public.jogo_manual from public, anon, authenticated;
grant select, insert, update, delete on public.jogo_manual to service_role;

create function interno.jogos_manuais_json(p_bolao_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    pg_catalog.jsonb_agg(pg_catalog.to_jsonb(j.dezenas) order by j.ordem),
    '[]'::jsonb
  )
    from public.jogo_manual j
   where j.bolao_id = p_bolao_id;
$$;

-- Hash da base: texto das cotas e, se houver, `|manual:` com os jogos manuais em ordem.
create function interno.hash_com_manuais(p_bolao_id uuid, p_cotas text)
returns bytea
language sql
stable
security definer
set search_path = ''
as $$
  select extensions.digest(
    pg_catalog.convert_to(
      coalesce(p_cotas, '') || coalesce(
        '|manual:' || (
          select pg_catalog.string_agg(pg_catalog.array_to_string(j.dezenas, ','), ';' order by j.ordem)
            from public.jogo_manual j
           where j.bolao_id = p_bolao_id
        ),
        ''
      ),
      'UTF8'
    ),
    'sha256'
  );
$$;

create or replace function interno.hash_base(p_bolao_id uuid)
returns bytea
language sql
stable
security definer
set search_path = ''
as $$
  select interno.hash_com_manuais(
    p_bolao_id,
    (select pg_catalog.string_agg(
              b.numero::text || ':' || b.titular_id::text || ':' || b.peso::text || ':' || b.valor_ct::text,
              ';' order by b.numero
            )
       from interno.base_atual(p_bolao_id) b)
  );
$$;

-- Mesmo hash, com as cotas congeladas no corte (cota_elegivel).
create function interno.hash_base_final(p_bolao_id uuid)
returns bytea
language sql
stable
security definer
set search_path = ''
as $$
  select interno.hash_com_manuais(
    p_bolao_id,
    (select pg_catalog.string_agg(
              ce.numero::text || ':' || ce.titular_id::text || ':' || ce.peso::text || ':' || ce.valor_ct::text,
              ';' order by ce.numero
            )
       from public.cota_elegivel ce
       join public.fechamento f on f.id = ce.fechamento_id
      where f.bolao_id = p_bolao_id)
  );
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
    'jogos_manuais', interno.jogos_manuais_json(p_bolao_id),
    'algoritmo_versao', v_fech.algoritmo_versao
  );
end;
$$;

create function public.salvar_jogos_manuais(p_bolao_id uuid, p_jogos jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_perfil uuid := interno.perfil_atual();
  v_fech public.fechamento;
  v_cfg public.config_loteria;
  v_max int;
  v_jogo jsonb;
  v_dezenas smallint[];
  v_lista jsonb := '[]'::jsonb;
  v_qtd int := 0;
  v_custo_ct bigint := 0;
  v_orcamento_ct bigint;
  v_antes jsonb;
  k int;
begin
  b := public.travar_bolao(p_bolao_id);
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  perform interno.exigir_sem_suspensao(v_perfil, b.id);

  if b.modo_numeros is distinct from 'manual' then
    perform interno.falhar('modo_sem_jogos_manuais');
  end if;
  if b.estado not in ('aberto', 'fechado')
     or exists (select 1 from public.lista_jogos l where l.bolao_id = b.id and l.selada_em is not null) then
    perform interno.falhar('estado_invalido');
  end if;
  if p_jogos is null or pg_catalog.jsonb_typeof(p_jogos) <> 'array'
     or pg_catalog.jsonb_array_length(p_jogos) > 1000 then
    perform interno.falhar('campo_invalido');
  end if;

  v_cfg := public.config_vigente(b.id);
  v_max := (v_cfg.limites_canal -> 'amigos' ->> 'dezenas_max')::int;

  -- Cada jogo: 6 a dezenas_max dezenas distintas em 1..universo, guardado em ordem crescente.
  for v_jogo in select value from pg_catalog.jsonb_array_elements(p_jogos)
  loop
    if pg_catalog.jsonb_typeof(v_jogo) <> 'array'
       or exists (
         select 1 from pg_catalog.jsonb_array_elements(v_jogo) e
          where pg_catalog.jsonb_typeof(e) <> 'number'
             or (e #>> '{}')::numeric <> pg_catalog.trunc((e #>> '{}')::numeric)
             or (e #>> '{}')::numeric < 1 or (e #>> '{}')::numeric > v_cfg.universo
       ) then
      perform interno.falhar('dezenas_invalidas');
    end if;
    select pg_catalog.array_agg(distinct (e #>> '{}')::smallint order by (e #>> '{}')::smallint)
      into v_dezenas
      from pg_catalog.jsonb_array_elements(v_jogo) e;
    if v_dezenas is null
       or pg_catalog.array_length(v_dezenas, 1) <> pg_catalog.jsonb_array_length(v_jogo)
       or pg_catalog.array_length(v_dezenas, 1) not between 6 and v_max then
      perform interno.falhar('dezenas_invalidas');
    end if;

    -- Dois jogos nunca têm 6 ou mais dezenas em comum.
    for k in 0 .. pg_catalog.jsonb_array_length(v_lista) - 1 loop
      if (
        select pg_catalog.count(*)
          from pg_catalog.jsonb_array_elements(v_lista -> k) e
         where (e #>> '{}')::smallint = any (v_dezenas)
      ) >= 6 then
        perform interno.falhar('jogos_repetidos');
      end if;
    end loop;

    v_lista := v_lista || pg_catalog.jsonb_build_array(pg_catalog.to_jsonb(v_dezenas));
    v_custo_ct := v_custo_ct
      + interno.combinacoes(pg_catalog.array_length(v_dezenas, 1), 6) * v_cfg.preco_base_ct;
    v_qtd := v_qtd + 1;
  end loop;

  -- Cabe no dinheiro: aberto = todas as cotas; nas 2 h = confirmado agora; depois do corte = congelado.
  select f.* into v_fech from public.fechamento f where f.bolao_id = b.id;
  if b.estado = 'aberto' then
    v_orcamento_ct := b.total_cotas::bigint * b.cota_ct;
  elsif v_fech.finalizado_em is not null then
    v_orcamento_ct := v_fech.orcamento_ct;
  else
    select coalesce(pg_catalog.sum(ba.valor_ct), 0)::bigint into v_orcamento_ct
      from interno.base_atual(b.id) ba;
  end if;
  if v_custo_ct > v_orcamento_ct then
    perform interno.falhar('orcamento_excedido');
  end if;

  v_antes := interno.jogos_manuais_json(b.id);
  if v_antes is distinct from v_lista then
    delete from public.jogo_manual j where j.bolao_id = b.id;
    insert into public.jogo_manual (bolao_id, ordem, dezenas, salvo_em)
    select b.id, x.ordem::int, array(select (d #>> '{}')::smallint from pg_catalog.jsonb_array_elements(x.jogo) d),
           interno.agora()
      from pg_catalog.jsonb_array_elements(v_lista) with ordinality as x(jogo, ordem);

    perform public.registrar_evento(
      b.id, 'jogos_manuais_salvos', v_perfil,
      pg_catalog.jsonb_build_object('jogos', v_qtd, 'custo_ct', v_custo_ct)
    );

    if b.estado = 'fechado' then
      if v_fech.finalizado_em is not null then
        update public.fechamento f
           set base_final_hash = interno.hash_base_final(b.id)
         where f.id = v_fech.id;
        perform interno.solicitar_montagem(b.id, 'final');
      else
        perform interno.solicitar_montagem(b.id, 'provisoria');
      end if;
    end if;
  end if;

  return pg_catalog.jsonb_build_object(
    'jogos', v_lista,
    'custo_ct', v_custo_ct,
    'orcamento_ct', v_orcamento_ct
  );
end;
$$;

comment on function public.salvar_jogos_manuais(uuid, jsonb) is 'rpc:autenticado';

create or replace function public.ler_fechamento(p_bolao_id uuid)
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
  v_ultima public.lista_jogos;
  v_tem_fech boolean := false;
  v_tem_lista boolean := false;
  v_qtd_jogos int := 0;
  v_fase text;
  v_cotas_pagas int := 0;
  v_total_pago_ct bigint := 0;
  v_cotas_fora int := 0;
  v_publicado_em timestamptz;
  v_previa jsonb := '[]'::jsonb;
  v_lista_json jsonb := null;
  v_res jsonb;
  v_verificacoes jsonb;
  v_pendentes_conf int;
  v_devolucoes_pend int;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador', 'participante']);

  select x.* into b from public.bolao x where x.id = p_bolao_id;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;

  v_cfg := public.config_vigente(p_bolao_id);

  select f.* into v_fech from public.fechamento f where f.bolao_id = p_bolao_id;
  v_tem_fech := found;

  select l.* into v_ultima
    from public.lista_jogos l
   where l.bolao_id = p_bolao_id
   order by (l.selada_em is not null) desc, l.versao desc
   limit 1;
  v_tem_lista := found;

  if v_tem_lista then
    select pg_catalog.count(*)::int into v_qtd_jogos
      from public.jogo j
     where j.lista_id = v_ultima.id;

    select coalesce(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object('ordem', sub.ordem, 'dezenas', pg_catalog.to_jsonb(sub.dezenas))
        order by sub.ordem asc
      ),
      '[]'::jsonb
    )
      into v_previa
      from (
        select j.ordem, j.dezenas
          from public.jogo j
         where j.lista_id = v_ultima.id
         order by j.ordem asc
         limit 3
      ) sub;

    v_lista_json := pg_catalog.jsonb_build_object(
      'id', v_ultima.id,
      'versao', v_ultima.versao,
      'base', v_ultima.base,
      'jogos', v_qtd_jogos,
      'custo_ct', v_ultima.custo_ct,
      'sobra_ct', v_ultima.sobra_ct,
      'dezenas_sugeridas_usadas', coalesce((v_ultima.resumo ->> 'dezenas_sugeridas_usadas')::int, 0),
      'previa', v_previa
    );
  end if;

  if b.estado = 'cancelado' then
    v_fase := 'cancelado';
  elsif b.estado in ('montado', 'registrado', 'sorteado', 'rateado', 'encerrado')
        or (v_tem_lista and v_ultima.selada_em is not null) then
    v_fase := 'selado';
  elsif b.estado in ('rascunho', 'aberto') then
    v_fase := 'aberto';
  elsif b.estado = 'fechado' and (not v_tem_fech or v_fech.finalizado_em is null) then
    v_fase := 'conciliando';
  elsif b.estado = 'fechado' and v_tem_fech and v_fech.finalizado_em is not null then
    if coalesce(v_fech.orcamento_ct, 0) < v_cfg.preco_base_ct
       or (v_tem_lista and v_ultima.base = 'final' and v_qtd_jogos = 0) then
      v_fase := 'sem_jogos';
    else
      v_fase := 'revisao';
    end if;
  else
    v_fase := 'aberto';
  end if;

  if v_tem_fech and v_fech.finalizado_em is not null then
    select pg_catalog.count(*)::int, coalesce(pg_catalog.sum(ce.valor_ct), 0)::bigint
      into v_cotas_pagas, v_total_pago_ct
      from public.cota_elegivel ce
     where ce.fechamento_id = v_fech.id;

    select coalesce((e.dados_publicaveis ->> 'cotas_fora')::int, 0)
      into v_cotas_fora
      from public.evento_auditoria e
     where e.bolao_id = p_bolao_id and e.tipo = 'conciliacao_encerrada'
     order by e.seq desc
     limit 1;
    v_cotas_fora := coalesce(v_cotas_fora, 0);
  else
    select pg_catalog.count(*)::int, coalesce(pg_catalog.sum(ba.valor_ct), 0)::bigint
      into v_cotas_pagas, v_total_pago_ct
      from interno.base_atual(p_bolao_id) ba;

    select pg_catalog.count(*)::int into v_cotas_fora
      from public.cota c
     where c.bolao_id = p_bolao_id
       and c.estado in ('reservada', 'aguardando_pagamento');
  end if;

  select pg_catalog.min(cv.publicado_em) into v_publicado_em
    from public.combinado_versao cv
   where cv.bolao_id = p_bolao_id;

  v_res := pg_catalog.jsonb_build_object(
    'estado', b.estado,
    'fase', v_fase,
    'fecha_em', b.fecha_em,
    'conciliacao_ate', b.conciliacao_ate,
    'selo_limite_em', b.selo_limite_em,
    'agora_servidor', interno.agora(),
    'compromisso_semente_hex', case when b.compromisso_semente is null then null else pg_catalog.encode(b.compromisso_semente, 'hex') end,
    'publicado_em', v_publicado_em,
    'formato', b.formato,
    'cotas_pagas', v_cotas_pagas,
    'total_pago_ct', v_total_pago_ct,
    'cotas_fora', v_cotas_fora,
    'lista', v_lista_json,
    'modo_numeros', b.modo_numeros
  );

  -- Somente o organizador recebe pendências de verificação, confirmação e devoluções (D-14.3, D-13.27).
  if interno.tem_papel(p_bolao_id, array['organizador']) then
    select coalesce(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'pagamento_id', p.id,
          'reserva_id', p.reserva_id,
          'nome_curto', pa.nome_curto,
          'valor_ct', coalesce(p.valor_recebido_ct, p.valor_esperado_ct),
          'chave_antiga_mascara', case when k.vigente_ate is not null then k.mascara else null end,
          'estado', p.estado
        )
        order by p.informado_em asc nulls last, p.criado_em asc, p.id asc
      ),
      '[]'::jsonb
    )
      into v_verificacoes
      from public.pagamento p
      join public.reserva r on r.id = p.reserva_id
      join public.participante pa on pa.id = r.participante_id
      left join public.chave_pix_historico k on k.id = p.recebedor_versao_id
     where p.bolao_id = p_bolao_id
       and p.estado = 'verificacao_pendente';

    select pg_catalog.count(*)::int into v_pendentes_conf
      from public.pagamento p
     where p.bolao_id = p_bolao_id
       and p.estado in ('informado', 'divergente');

    select pg_catalog.count(*)::int into v_devolucoes_pend
      from public.ajuste_cota a
     where a.bolao_id = p_bolao_id
       and a.tipo <> 'transferencia'
       and a.estado in ('pendente', 'parcial');

    v_res := v_res || pg_catalog.jsonb_build_object(
      'verificacoes_pendentes', v_verificacoes,
      'pendentes_confirmacao', v_pendentes_conf,
      'devolucoes_pendentes', v_devolucoes_pend,
      'jogos_manuais', interno.jogos_manuais_json(p_bolao_id)
    );
  end if;

  return v_res;
end;
$$;

revoke execute on function interno.jogos_manuais_json(uuid) from public, anon, authenticated;
revoke execute on function interno.hash_com_manuais(uuid, text) from public, anon, authenticated;
revoke execute on function interno.hash_base_final(uuid) from public, anon, authenticated;
grant execute on function interno.jogos_manuais_json(uuid) to service_role;
grant execute on function interno.hash_com_manuais(uuid, text) to service_role;
grant execute on function interno.hash_base_final(uuid) to service_role;
revoke execute on function public.salvar_jogos_manuais(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.salvar_jogos_manuais(uuid, jsonb) to authenticated;
