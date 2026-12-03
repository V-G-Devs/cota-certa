-- F08.4: base atual e hash, entrada da montagem, gravação de candidata versionada com validação
-- de custos/sobra/repetição (§8.1), Broadcast Realtime, pedido assíncrono via pg_net e sweep
-- pg_cron repedir_montagens (Review Focus 2).

create extension if not exists pg_net;

-- Cotas elegíveis no momento: pagas, com titular, fora de reserva desistente (preservando cota transferida).
create function interno.base_atual(p_bolao_id uuid)
returns table (
  cota_id uuid,
  numero int,
  titular_id uuid,
  peso int,
  valor_ct bigint
)
language sql
stable
security definer
set search_path = ''
as $$
  select c.id as cota_id,
         c.numero,
         c.titular_id,
         1 as peso,
         c.valor_ct
    from public.cota c
    left join public.reserva r on r.id = c.reserva_id
   where c.bolao_id = p_bolao_id
     and c.estado = 'paga'
     and c.titular_id is not null
     and (r.id is null or r.estado <> 'desistente' or r.participante_id <> c.titular_id)
   order by c.numero asc;
$$;

-- SHA-256 de "numero:titular_id:peso:valor_ct" unidos por ';', em ordem crescente de número.
create function interno.hash_base(p_bolao_id uuid)
returns bytea
language sql
stable
security definer
set search_path = ''
as $$
  select extensions.digest(
    pg_catalog.convert_to(
      coalesce(
        (select pg_catalog.string_agg(
                  b.numero::text || ':' || b.titular_id::text || ':' || b.peso::text || ':' || b.valor_ct::text,
                  ';' order by b.numero
                )
           from interno.base_atual(p_bolao_id) b),
        ''
      ),
      'UTF8'
    ),
    'sha256'
  );
$$;

-- C(n, k) em bigint exato para validação de custo por jogo.
create function interno.combinacoes(p_n int, p_k int)
returns bigint
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_r bigint := 1;
  v_i int;
begin
  if p_k < 0 or p_k > p_n then
    return 0;
  end if;
  for v_i in 0..(p_k - 1) loop
    v_r := (v_r * (p_n - v_i)) / (v_i + 1);
  end loop;
  return v_r;
end;
$$;

-- Entrada congelada lida pela Edge de serviço processar_lista (nunca acessível ao cliente).
create function interno.ler_entrada_montagem(p_bolao_id uuid)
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
    'ranking', interno.ranking_sugestoes(p_bolao_id),
    'jogos_manuais', '[]'::jsonb,
    'algoritmo_versao', v_fech.algoritmo_versao
  );
end;
$$;

-- Grava nova versão de lista candidata após validar base, dezenas, custos, orçamento, sobra e repetição.
create function interno.montar_jogos(
  p_bolao_id uuid,
  p_base text,
  p_base_hash bytea,
  p_lista jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_fech public.fechamento;
  v_cfg public.config_loteria;
  v_expected_hash bytea;
  v_orcamento_ct bigint;
  v_preco_base_ct bigint;
  v_universo smallint;
  v_base_dez int;
  v_dezenas_max int;
  v_formato text;
  v_custo_ct bigint;
  v_sobra_ct bigint;
  v_resumo jsonb;
  v_jogos jsonb;
  v_ultima public.lista_jogos;
  v_versao int;
  v_lista_id uuid;
  v_qtd_jogos int := 0;
  v_soma_custo bigint := 0;
  v_tipo_evento text;
  v_item jsonb;
  v_ordem int;
  v_dezenas smallint[];
  v_custo_item bigint;
  v_origem text;
  v_custo_esperado bigint;
  v_ordens int[] := '{}'::int[];
  v_dezenas_lista jsonb[] := '{}'::jsonb[];
  v_tem_repetido boolean := false;
begin
  b := public.travar_bolao(p_bolao_id);

  if b.estado <> 'fechado'
     or exists (select 1 from public.lista_jogos l where l.bolao_id = p_bolao_id and l.selada_em is not null) then
    perform interno.falhar('estado_invalido');
  end if;

  select f.* into v_fech from public.fechamento f where f.bolao_id = p_bolao_id;
  if not found then
    perform interno.falhar('estado_invalido');
  end if;

  if p_base is null or p_base not in ('provisoria', 'final') then
    perform interno.falhar('campo_invalido');
  end if;

  if p_base = 'final' then
    if v_fech.finalizado_em is null then
      perform interno.falhar('base_final_pendente');
    end if;
    v_expected_hash := v_fech.base_final_hash;
    v_orcamento_ct := v_fech.orcamento_ct;
  else
    if v_fech.finalizado_em is not null then
      perform interno.falhar('base_mudou');
    end if;
    v_expected_hash := interno.hash_base(p_bolao_id);
    select coalesce(pg_catalog.sum(ba.valor_ct), 0)::bigint
      into v_orcamento_ct
      from interno.base_atual(p_bolao_id) ba;
  end if;

  if p_base_hash is distinct from v_expected_hash then
    perform interno.falhar('base_mudou');
  end if;

  if p_lista is null or pg_catalog.jsonb_typeof(p_lista) <> 'object' then
    perform interno.falhar('campo_invalido');
  end if;

  v_formato := p_lista ->> 'formato';
  if v_formato is distinct from b.formato then
    perform interno.falhar('campo_invalido');
  end if;

  v_custo_ct := (p_lista ->> 'custo_ct')::bigint;
  v_sobra_ct := (p_lista ->> 'sobra_ct')::bigint;
  v_resumo := coalesce(p_lista -> 'resumo', '{}'::jsonb);
  v_jogos := p_lista -> 'jogos';

  if v_custo_ct is null or v_sobra_ct is null or v_custo_ct < 0 or v_sobra_ct < 0
     or v_jogos is null or pg_catalog.jsonb_typeof(v_jogos) <> 'array' then
    perform interno.falhar('campo_invalido');
  end if;

  v_cfg := public.config_vigente(p_bolao_id);
  v_preco_base_ct := v_cfg.preco_base_ct;
  v_universo := v_cfg.universo;
  v_base_dez := v_cfg.base::int;
  v_dezenas_max := (v_cfg.limites_canal -> 'amigos' ->> 'dezenas_max')::int;

  -- Valida cada jogo individualmente (ordem, dezenas, custo, origem).
  for v_item in
    select value from pg_catalog.jsonb_array_elements(v_jogos)
  loop
    v_ordem := (v_item ->> 'ordem')::int;
    v_custo_item := (v_item ->> 'custo_ct')::bigint;
    v_origem := v_item ->> 'origem';

    if v_ordem is null or v_ordem < 1 or v_ordem = any(v_ordens) then
      perform interno.falhar('campo_invalido', 'ordem');
    end if;
    if v_origem is null or v_origem not in ('ranking', 'surpresinha', 'manual') then
      perform interno.falhar('campo_invalido', 'origem');
    end if;
    if pg_catalog.jsonb_typeof(v_item -> 'dezenas') <> 'array' then
      perform interno.falhar('dezenas_invalidas');
    end if;

    select pg_catalog.array_agg((d.val)::smallint order by d.ord)
      into v_dezenas
      from pg_catalog.jsonb_array_elements_text(v_item -> 'dezenas') with ordinality as d(val, ord);

    if not interno.dezenas_validas(v_dezenas, v_universo)
       or pg_catalog.array_length(v_dezenas, 1) > v_dezenas_max then
      perform interno.falhar('dezenas_invalidas');
    end if;

    v_custo_esperado := interno.combinacoes(pg_catalog.array_length(v_dezenas, 1), v_base_dez) * v_preco_base_ct;
    if v_custo_item is distinct from v_custo_esperado then
      perform interno.falhar('custo_invalido');
    end if;

    v_ordens := pg_catalog.array_append(v_ordens, v_ordem);
    v_soma_custo := v_soma_custo + v_custo_item;
    v_qtd_jogos := v_qtd_jogos + 1;
  end loop;

  if v_soma_custo <> v_custo_ct then
    perform interno.falhar('custo_invalido');
  end if;

  if v_custo_ct > v_orcamento_ct then
    perform interno.falhar('orcamento_excedido');
  end if;

  if v_sobra_ct <> (v_orcamento_ct - v_custo_ct)
     or (v_sobra_ct >= v_preco_base_ct and coalesce(v_resumo ->> 'motivo_sobra', '') <> 'capacidade_canal') then
    perform interno.falhar('sobra_invalida');
  end if;

  -- Nenhum par de jogos pode ter 6 ou mais dezenas em comum (§8.1).
  if v_qtd_jogos > 1 then
    with parsed as (
      select (elem ->> 'ordem')::int as ordem,
             (select pg_catalog.array_agg(x::smallint)
                from pg_catalog.jsonb_array_elements_text(elem -> 'dezenas') as x) as dezenas
        from pg_catalog.jsonb_array_elements(v_jogos) as elem
    )
    select exists (
      select 1
        from parsed pa
        join parsed pb on pa.ordem < pb.ordem
       where pg_catalog.cardinality(
               array(
                 select pg_catalog.unnest(pa.dezenas)
                 intersect
                 select pg_catalog.unnest(pb.dezenas)
               )
             ) >= 6
    ) into v_tem_repetido;

    if v_tem_repetido then
      perform interno.falhar('jogos_repetidos');
    end if;
  end if;

  -- Idempotência: se a última lista já tem a mesma base e o mesmo base_hash, devolve o id dela.
  select l.* into v_ultima
    from public.lista_jogos l
   where l.bolao_id = p_bolao_id
   order by l.versao desc
   limit 1;

  if found and v_ultima.base = p_base and v_ultima.base_hash = p_base_hash then
    return v_ultima.id;
  end if;

  v_versao := coalesce(v_ultima.versao, 0) + 1;

  insert into public.lista_jogos (
    bolao_id, fechamento_id, versao, base, base_hash, formato,
    custo_ct, sobra_ct, resumo, criada_em
  )
  values (
    p_bolao_id, v_fech.id, v_versao, p_base, p_base_hash, v_formato,
    v_custo_ct, v_sobra_ct, v_resumo, interno.agora()
  )
  returning id into v_lista_id;

  insert into public.jogo (lista_id, ordem, dezenas, custo_ct, origem)
  select v_lista_id,
         (elem ->> 'ordem')::int,
         (select pg_catalog.array_agg(x::smallint order by x::smallint)
            from pg_catalog.jsonb_array_elements_text(elem -> 'dezenas') as x),
         (elem ->> 'custo_ct')::bigint,
         elem ->> 'origem'
    from pg_catalog.jsonb_array_elements(v_jogos) as elem;

  v_tipo_evento := case when v_versao = 1 then 'jogos_montados' else 'jogos_remontados' end;

  perform public.registrar_evento(
    p_bolao_id,
    v_tipo_evento,
    null,
    pg_catalog.jsonb_build_object(
      'versao', v_versao,
      'base', p_base,
      'jogos', v_qtd_jogos,
      'custo_ct', v_custo_ct,
      'sobra_ct', v_sobra_ct
    )
  );

  -- Broadcast no canal privado bolao:<id> para invalidar E02 em tempo real.
  perform realtime.send(
    pg_catalog.jsonb_build_object('versao', v_versao),
    'fechamento',
    'bolao:' || p_bolao_id::text,
    true
  );

  return v_lista_id;
end;
$$;

-- Solicita montagem assíncrona via pg_net para a Edge processar_lista.
-- URL e token lidos do Vault no momento da chamada (nunca em cron.job nem em texto fixo).
create or replace function interno.solicitar_montagem(p_bolao_id uuid, p_base text)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text;
  v_token text;
begin
  select s.decrypted_secret into v_url
    from vault.decrypted_secrets s
   where s.name = 'url_funcoes'
   limit 1;

  select s.decrypted_secret into v_token
    from vault.decrypted_secrets s
   where s.name = 'token_servico'
   limit 1;

  if v_url is null or v_url = '' or v_token is null or v_token = '' then
    return null;
  end if;

  return net.http_post(
    url := pg_catalog.rtrim(v_url, '/') || '/processar_lista',
    body := pg_catalog.jsonb_build_object('bolao_id', p_bolao_id::text, 'base', p_base),
    headers := pg_catalog.jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || v_token
    )
  );
end;
$$;

-- Trigger de remontagem: quando cotas mudam de estado durante as 2 h de conciliação,
-- pede nova candidata provisória sem alterar o código da F06.
create function interno.pedir_remontagem_trg()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  v_hash bytea;
  v_ultimo_hash bytea;
begin
  for r in
    select distinct b.id as bolao_id
      from novas n
      join public.bolao b on b.id = n.bolao_id
      join public.fechamento f on f.bolao_id = b.id
     where b.estado = 'fechado'
       and f.finalizado_em is null
     order by b.id
  loop
    v_hash := interno.hash_base(r.bolao_id);
    select l.base_hash into v_ultimo_hash
      from public.lista_jogos l
     where l.bolao_id = r.bolao_id
     order by l.versao desc
     limit 1;

    if not found or v_ultimo_hash is distinct from v_hash then
      perform interno.solicitar_montagem(r.bolao_id, 'provisoria');
    end if;
  end loop;
  return null;
end;
$$;

create trigger pedir_remontagem_insert
  after insert on public.cota
  referencing new table as novas
  for each statement execute function interno.pedir_remontagem_trg();

create trigger pedir_remontagem_update
  after update on public.cota
  referencing new table as novas
  for each statement execute function interno.pedir_remontagem_trg();

-- Sweep pg_cron: repede montagem de bolões fechados cuja última lista não bate com o base_hash esperado.
create function interno.repedir_montagens()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  v_base text;
  v_expected_hash bytea;
  v_ultima public.lista_jogos;
  v_n int := 0;
begin
  for r in
    select b.id as bolao_id, f.finalizado_em, f.base_final_hash
      from public.bolao b
      join public.fechamento f on f.bolao_id = b.id
     where b.estado = 'fechado'
     order by b.id
  loop
    if r.finalizado_em is not null then
      v_base := 'final';
      v_expected_hash := r.base_final_hash;
    else
      v_base := 'provisoria';
      v_expected_hash := interno.hash_base(r.bolao_id);
    end if;

    select l.* into v_ultima
      from public.lista_jogos l
     where l.bolao_id = r.bolao_id
     order by l.versao desc
     limit 1;

    if not found or v_ultima.base <> v_base or v_ultima.base_hash is distinct from v_expected_hash then
      perform interno.solicitar_montagem(r.bolao_id, v_base);
      v_n := v_n + 1;
    end if;
  end loop;
  return v_n;
end;
$$;

revoke execute on function
  interno.base_atual(uuid),
  interno.hash_base(uuid),
  interno.combinacoes(int, int),
  interno.ler_entrada_montagem(uuid),
  interno.montar_jogos(uuid, text, bytea, jsonb),
  interno.solicitar_montagem(uuid, text),
  interno.pedir_remontagem_trg(),
  interno.repedir_montagens()
  from public, anon, authenticated;

grant execute on function
  interno.base_atual(uuid),
  interno.hash_base(uuid),
  interno.combinacoes(int, int),
  interno.ler_entrada_montagem(uuid),
  interno.montar_jogos(uuid, text, bytea, jsonb),
  interno.solicitar_montagem(uuid, text),
  interno.repedir_montagens()
  to service_role;

select cron.schedule('repedir_montagens', '* * * * *', 'select interno.repedir_montagens()');
