-- F09.1: registro de cada jogo na lotérica como série de versões imutáveis (registro_jogo), versão
-- vigente por jogo (interno.registro_vigente), maior resto no banco pelo mesmo contrato do F01
-- (interno.distribuir_maior_resto, D-13.5) e interno.tem_aposta_registrada de verdade (substitui o
-- gancho da F08). RLS ligada e nenhum acesso direto do cliente: leitura e escrita só pelas RPCs da F09.

create table public.registro_jogo (
  jogo_id uuid not null references public.jogo(id) on delete restrict,
  versao int not null check (versao >= 1),
  status text not null check (status in ('registrado', 'corrigido', 'desfeito', 'nao_registrado')),
  volante int null check (volante is null or volante >= 1),
  dezenas_reais smallint[] null check (dezenas_reais is null or interno.dezenas_validas(dezenas_reais, 60::smallint)),
  custo_real_ct bigint null check (custo_real_ct is null or custo_real_ct > 0),
  registrado_em timestamptz null,
  declarado_em timestamptz not null,
  motivo text null check (motivo is null or char_length(motivo) <= 500),
  prova_arquivo_id uuid null,            -- FK para arquivo acrescentada na F10
  ator_id uuid not null references public.perfil(id) on delete restrict,
  primary key (jogo_id, versao),
  -- correção traz as dezenas reais e o custo; as demais versões não
  constraint registro_jogo_corrigido_check check (
    (status = 'corrigido') = (dezenas_reais is not null)
    and (status = 'corrigido') = (custo_real_ct is not null))
);

-- Versões nunca mudam nem somem: correção acrescenta versão nova (D-14.1).
create function interno.bloquear_alteracao_registro()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform interno.falhar('item_selado_imutavel');
  return null;
end;
$$;

create trigger bloquear_alteracao_registro
  before update or delete on public.registro_jogo
  for each row execute function interno.bloquear_alteracao_registro();

create trigger bloquear_truncate_registro
  before truncate on public.registro_jogo
  for each statement execute function interno.bloquear_alteracao_registro();

alter table public.registro_jogo enable row level security;
revoke all on public.registro_jogo from public, anon, authenticated;

-- Última versão de cada jogo que já tem alguma; dezenas efetivas = reais (correção) ou planejadas.
create view interno.registro_vigente as
  select distinct on (r.jogo_id)
         r.jogo_id,
         r.versao,
         r.status,
         coalesce(r.dezenas_reais, j.dezenas) as dezenas_efetivas,
         r.volante
    from public.registro_jogo r
    join public.jogo j on j.id = r.jogo_id
   order by r.jogo_id, r.versao desc;

revoke all on interno.registro_vigente from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- Maior resto (01 §8.4): parcela = total × peso div W; os centavos que faltam vão às maiores sobras,
-- empate pelo menor desempate (número da cota); soma = total. Mesmos erros de distribuirMaiorResto
-- (vetores/maior_resto.json); sem cotas → pesos_invalidos. Contas em numeric: total × peso não estoura.

create function interno.distribuir_maior_resto(p_total_ct bigint, p_pesos int[], p_desempate int[])
returns bigint[]
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_n int := coalesce(pg_catalog.cardinality(p_pesos), 0);
  v_w numeric;
  v_res bigint[];
begin
  if p_total_ct is null or p_total_ct < 0 then
    perform interno.falhar('total_invalido');
  end if;
  if v_n = 0 then
    perform interno.falhar('pesos_invalidos', 'sem cotas');
  end if;
  if v_n <> coalesce(pg_catalog.cardinality(p_desempate), 0)
     or pg_catalog.array_ndims(p_pesos) <> 1 or pg_catalog.array_ndims(p_desempate) <> 1 then
    perform interno.falhar('entrada_invalida');
  end if;
  if exists (select 1 from pg_catalog.unnest(p_desempate) d where d is null)
     or (select pg_catalog.count(distinct d) from pg_catalog.unnest(p_desempate) d) <> v_n then
    perform interno.falhar('entrada_invalida', 'desempate repetido');
  end if;
  if exists (select 1 from pg_catalog.unnest(p_pesos) p where p is null or p < 0) then
    perform interno.falhar('pesos_invalidos');
  end if;
  select pg_catalog.sum(p::numeric) into v_w from pg_catalog.unnest(p_pesos) p;
  if v_w = 0 then
    perform interno.falhar('pesos_invalidos', 'soma zero');
  end if;

  with base as (
    select x.i,
           x.desempate,
           pg_catalog.div(p_total_ct::numeric * x.peso, v_w) as parcela,
           pg_catalog.mod(p_total_ct::numeric * x.peso, v_w) as resto
      from rows from (pg_catalog.unnest(p_pesos), pg_catalog.unnest(p_desempate))
        with ordinality as x(peso, desempate, i)
  ), ordenado as (
    select b.i, b.parcela,
           p_total_ct - pg_catalog.sum(b.parcela) over () as faltam,
           pg_catalog.row_number() over (order by b.resto desc, b.desempate asc) as pos
      from base b
  )
  select pg_catalog.array_agg((o.parcela + case when o.pos <= o.faltam then 1 else 0 end)::bigint order by o.i)
    into v_res
    from ordenado o;
  return v_res;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Aposta registrada (substitui o gancho da F08 usado por cancelar_bolao): algum jogo da lista selada
-- com versão vigente registrado ou corrigido.

create or replace function interno.tem_aposta_registrada(p_bolao_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  return exists (
    select 1
      from public.lista_jogos l
      join public.jogo j on j.lista_id = l.id
      join interno.registro_vigente rv on rv.jogo_id = j.id
     where l.bolao_id = p_bolao_id
       and l.selada_em is not null
       and rv.status in ('registrado', 'corrigido'));
end;
$$;

revoke execute on function
  interno.bloquear_alteracao_registro(),
  interno.distribuir_maior_resto(bigint, int[], int[]),
  interno.tem_aposta_registrada(uuid)
  from public, anon, authenticated;
grant execute on function
  interno.distribuir_maior_resto(bigint, int[], int[]),
  interno.tem_aposta_registrada(uuid)
  to service_role;
