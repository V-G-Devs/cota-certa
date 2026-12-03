-- F04.7: "Seus bolões" com contagens, passo do rascunho e cursor (estende a F03.5), painel do
-- organizador (A06) e expiração de rascunhos parados (D-14.1, L-18).

-- Chave de ordem única e crescente: (grupo, k, id). Grupo 1 (ativos) por fecha_em crescente; 2
-- (rascunhos) e 3 (encerrados/cancelados) por atualizado_em decrescente — por isso k = -época.
create function interno.ordem_meus_boloes(p_grupo int, p_fecha_em timestamptz, p_atualizado_em timestamptz)
returns numeric
language sql
immutable
set search_path = ''
as $$
  select case when p_grupo = 1 then coalesce(extract(epoch from p_fecha_em), 99999999999)
              else -extract(epoch from p_atualizado_em) end;
$$;

-- estende a F03.5: contagens, passo_rascunho e cursor (mesma assinatura, chaves, filtros e ordem)
create or replace function public.listar_meus_boloes(p_cursor text default null, p_limite int default 30)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_perfil uuid;
  v_limite int := greatest(coalesce(p_limite, 30), 0);
  v_c jsonb;
  v_c_grupo int;
  v_c_k numeric;
  v_c_id text;
  v_itens jsonb;
  v_ultimo jsonb;
  v_linhas jsonb;
  v_mais boolean;
begin
  v_perfil := interno.perfil_atual();
  if p_cursor is not null then
    begin
      v_c := pg_catalog.convert_from(pg_catalog.decode(p_cursor, 'base64'), 'UTF8')::jsonb;
      v_c_grupo := (v_c ->> 0)::int;
      v_c_k := (v_c ->> 1)::numeric;
      v_c_id := (v_c ->> 2)::uuid::text;
    exception when others then
      perform interno.falhar('cursor_invalido');
    end;
    if v_c_grupo is null or v_c_k is null or v_c_id is null then
      perform interno.falhar('cursor_invalido');
    end if;
  end if;

  with papel as (
    -- um papel por bolão, por prioridade organizador > coorganizador > participante
    select distinct on (bp.bolao_id) bp.bolao_id, bp.papel
      from public.bolao_papel bp
     where bp.perfil_id = v_perfil and bp.ativo
     order by bp.bolao_id,
              case bp.papel when 'organizador' then 1 when 'coorganizador' then 2 else 3 end
  ), visiveis as (
    select b.id, b.nome, b.cor, b.estado, pa.papel, c.nome as concurso_nome, b.fecha_em,
           c.sorteio_previsto_em, b.total_cotas, b.atualizado_em,
           case when b.estado in ('encerrado', 'cancelado') then 3
                when b.estado = 'rascunho' then 2
                else 1 end as grupo
      from papel pa
      join public.bolao b on b.id = pa.bolao_id
      join public.concurso c on c.id = b.concurso_id
     where b.estado <> 'rascunho' or pa.papel = 'organizador'
  ), ordenados as (
    select v.*, interno.ordem_meus_boloes(v.grupo, v.fecha_em, v.atualizado_em) as k
      from visiveis v
  )
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('g', x.grupo, 'k', x.k::text, 'id', x.id, 'item', x.item)
           order by x.grupo, x.k, x.id::text), '[]'::jsonb)
    into v_linhas
    from (
  select o.grupo, o.k, o.id, pg_catalog.jsonb_build_object(
           'bolao_id', o.id, 'nome', o.nome, 'cor', o.cor, 'estado', o.estado, 'papel', o.papel,
           'concurso_nome', o.concurso_nome, 'fecha_em', o.fecha_em,
           'sorteio_previsto_em', o.sorteio_previsto_em, 'total_cotas', o.total_cotas,
           'atualizado_em', o.atualizado_em,
           'contagens', interno.contagens_cotas(o.id),
           'passo_rascunho', case when o.estado <> 'rascunho' then null
                                  when exists (select 1 from public.chave_pix_historico k
                                                where k.bolao_id = o.id and k.versao = 1) then 'combinados'
                                  else 'cotas' end) as item
    from ordenados o
   where p_cursor is null or (o.grupo, o.k, o.id::text) > (v_c_grupo, v_c_k, v_c_id)
   order by o.grupo, o.k, o.id::text
   limit v_limite + 1) x;

  v_mais := pg_catalog.jsonb_array_length(v_linhas) > v_limite;
  select coalesce(pg_catalog.jsonb_agg(l.v -> 'item' order by l.o), '[]'::jsonb) into v_itens
    from pg_catalog.jsonb_array_elements(v_linhas) with ordinality as l(v, o)
   where l.o <= v_limite;

  if v_mais and v_limite > 0 then
    v_ultimo := v_linhas -> (v_limite - 1);
    return pg_catalog.jsonb_build_object('itens', v_itens, 'proximo_cursor',
      pg_catalog.translate(pg_catalog.encode(pg_catalog.convert_to(
        pg_catalog.jsonb_build_array((v_ultimo ->> 'g')::int, v_ultimo ->> 'k', v_ultimo ->> 'id')::text, 'UTF8'), 'base64'), E'\n', ''));
  end if;
  return pg_catalog.jsonb_build_object('itens', v_itens, 'proximo_cursor', null);
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Painel do organizador (A06). Organizador e co-organizador; nunca telefone nem chave (D-14.3).

create function public.ler_painel(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  c public.concurso;
  v_perfil uuid;
  v_papel text;
  v_atual int;
  v_etapas jsonb := '[]'::jsonb;
  v_def record;
  v_coorg jsonb;
  v_codigo text;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador']);
  v_perfil := interno.perfil_atual();
  select x.* into b from public.bolao x where x.id = p_bolao_id;
  select x.* into c from public.concurso x where x.id = b.concurso_id;
  select bp.papel into v_papel from public.bolao_papel bp
   where bp.bolao_id = p_bolao_id and bp.perfil_id = v_perfil and bp.ativo and bp.papel in ('organizador', 'coorganizador')
   order by case bp.papel when 'organizador' then 1 else 2 end limit 1;

  -- índice da etapa atual (0..6); 7 = todas feitas; -1 = nenhuma começou
  v_atual := case b.estado
    when 'rascunho' then -1 when 'cancelado' then -1
    when 'aberto' then 0 when 'fechado' then 2 when 'montado' then 4 when 'registrado' then 5
    else 7 end;
  for v_def in
    select * from (values
      (0, 'aberto', 'Aberto', null::timestamptz),
      (1, 'fechamento', 'Fechamento', b.fecha_em),
      (2, 'conciliacao', 'Confirmar pagos (2h)', b.conciliacao_ate),
      (3, 'selo', 'Selo', b.selo_limite_em),
      (4, 'registro', 'Registro', c.encerra_apostas_em),
      (5, 'fotos', 'Fotos até o sorteio', c.sorteio_previsto_em),
      (6, 'sorteio', 'Sorteio', c.sorteio_previsto_em)) as e(i, chave, rotulo, quando)
    order by e.i
  loop
    v_etapas := v_etapas || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'chave', v_def.chave, 'rotulo', v_def.rotulo, 'quando', v_def.quando,
      'situacao', case when v_def.i < v_atual then 'feita' when v_def.i = v_atual then 'atual' else 'futura' end));
  end loop;

  select pg_catalog.jsonb_build_object('nome_curto', p.nome_curto) into v_coorg
    from public.bolao_papel bp join public.perfil p on p.id = bp.perfil_id
   where bp.bolao_id = p_bolao_id and bp.papel = 'coorganizador' and bp.ativo
   limit 1;

  select x.codigo into v_codigo from public.convite x
   where x.bolao_id = p_bolao_id and x.finalidade = 'participacao' and x.revogado_em is null
   order by x.criado_em desc limit 1;

  return pg_catalog.jsonb_build_object(
    'bolao', pg_catalog.jsonb_build_object(
      'id', b.id, 'nome', b.nome, 'cor', b.cor, 'estado', b.estado, 'codigo', v_codigo,
      'cota_ct', b.cota_ct, 'total_cotas', b.total_cotas, 'max_por_pessoa', b.max_por_pessoa,
      'fecha_em', b.fecha_em, 'conciliacao_ate', b.conciliacao_ate, 'selo_limite_em', b.selo_limite_em,
      'exige_aprovacao', b.exige_aprovacao, 'formato', b.formato, 'modo_numeros', b.modo_numeros,
      'compromisso_hex', pg_catalog.encode(b.compromisso_semente, 'hex'),
      'concurso_nome', c.nome, 'sorteio_previsto_em', c.sorteio_previsto_em),
    'papel', v_papel,
    'contagens', interno.contagens_cotas(p_bolao_id),
    'etapas', v_etapas,
    'pendencias', interno.pendencias_painel(p_bolao_id),
    'coorganizador', v_coorg);
end;
$$;

comment on function public.ler_painel(uuid) is 'rpc:autenticado';

-- ---------------------------------------------------------------------------------------------
-- Rascunho sem edição há mais que rascunho_expira (30 dias) vai a cancelado (D-14.1, L-18).

create function interno.expirar_rascunhos()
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
    select b.id from public.bolao b
     where b.estado = 'rascunho'
       and b.atualizado_em < pg_catalog.now() - ((interno.regras_bolao(b.id)) ->> 'rascunho_expira')::interval
     order by b.id
     for update skip locked
  loop
    -- cancelado exige configuração congelada (check da F02): congela a vigente
    update public.bolao
       set estado = 'cancelado', cancelado_motivo = 'rascunho_expirado',
           config_versao_id = (public.config_vigente(r.id)).id
     where id = r.id;
    perform public.registrar_evento(r.id, 'bolao_cancelado', null, '{"motivo":"rascunho_expirado"}'::jsonb);
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;

revoke execute on function interno.ordem_meus_boloes(int, timestamptz, timestamptz), interno.expirar_rascunhos()
  from public, anon, authenticated;
grant execute on function interno.expirar_rascunhos() to service_role;
revoke execute on function public.ler_painel(uuid) from public, anon, authenticated;
grant execute on function public.ler_painel(uuid) to authenticated;

-- Job diário às 03:00 de Brasília (06:00 UTC). Texto sem segredo; roda como o dono.
select cron.schedule('expirar_rascunhos', '0 6 * * *', 'select interno.expirar_rascunhos()');
