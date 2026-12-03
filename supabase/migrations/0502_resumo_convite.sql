-- F05.2: resumo público do convite (/b/CODIGO) e o serviço da Edge obter_convite com limite por IP.
-- O visitante vê só contagens, nunca nomes nem telefones (D-14.7, L-52). Rascunho não vaza: responde
-- como inexistente. Fora de `aberto`, só nome, estado e fecha_em (L-23).

-- Código como o usuário digitou → forma canônica (só A–Z e 0–9, maiúsculas).
create function interno.normalizar_codigo(p_codigo text)
returns text
language sql
immutable
set search_path = ''
as $$
  select pg_catalog.upper(pg_catalog.regexp_replace(coalesce(p_codigo, ''), '[^A-Za-z0-9]', '', 'g'));
$$;

-- Iniciais para o avatar: primeira letra do primeiro e do último nome; uma palavra → duas letras.
create function interno.iniciais(p_nome text)
returns text
language sql
immutable
set search_path = ''
as $$
  with p as (select pg_catalog.regexp_split_to_array(pg_catalog.btrim(coalesce(p_nome, '')), '\s+') a)
  select pg_catalog.upper(case
    when p.a[1] = '' then '?'
    when pg_catalog.cardinality(p.a) = 1 then pg_catalog.left(p.a[1], 2)
    else pg_catalog.left(p.a[1], 1) || pg_catalog.left(p.a[pg_catalog.cardinality(p.a)], 1) end)
    from p;
$$;

-- Situação de quem está logado no convite: papel, cotas, reserva ativa, fila e aceite. Só do próprio.
create function interno.minha_situacao_convite(p_bolao_id uuid, p_perfil_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_papel text;
  v_part public.participante;
  v_fila public.fila_entrada;
  v_posicao int;
  v_aceite int;
  v_vigente int;
begin
  if p_perfil_id is null then
    return null;
  end if;
  select bp.papel into v_papel from public.bolao_papel bp
   where bp.bolao_id = p_bolao_id and bp.perfil_id = p_perfil_id and bp.ativo
   order by case bp.papel when 'organizador' then 1 when 'coorganizador' then 2 else 3 end limit 1;
  select pa.* into v_part from public.participante pa where pa.bolao_id = p_bolao_id and pa.perfil_id = p_perfil_id;
  if v_papel is null and v_part.id is null then
    return null;
  end if;

  if v_part.id is not null then
    select f.* into v_fila from public.fila_entrada f
     where f.participante_id = v_part.id
     order by (f.estado in ('aguardando', 'ofertada', 'aprovada')) desc, f.entrou_em desc limit 1;
    if v_fila.id is not null and v_fila.estado = 'aguardando' and v_fila.motivo = 'lotacao' then
      select 1 + count(*)::int into v_posicao from public.fila_entrada f
       where f.bolao_id = p_bolao_id and f.estado = 'aguardando' and f.motivo = 'lotacao'
         and (f.entrou_em, f.id::text) < (v_fila.entrou_em, v_fila.id::text);
    end if;
    select max(cv.versao) into v_aceite from public.aceite_combinado a
      join public.combinado_versao cv on cv.id = a.versao_id where a.participante_id = v_part.id;
  end if;
  select max(cv.versao) into v_vigente from public.combinado_versao cv where cv.bolao_id = p_bolao_id;

  return pg_catalog.jsonb_build_object(
    'papel', coalesce(v_papel, 'participante'),
    'cotas', (select count(*)::int from public.cota c where c.titular_id = v_part.id and c.estado <> 'livre'),
    'reserva_ativa_id', (select r.id from public.reserva r where r.participante_id = v_part.id and r.estado = 'ativa'
                          order by r.criada_em desc limit 1),
    'fila', case when v_fila.id is null then null else pg_catalog.jsonb_build_object(
              'id', v_fila.id, 'motivo', v_fila.motivo, 'estado', v_fila.estado, 'posicao', v_posicao,
              'quantidade', v_fila.quantidade, 'oferta_ate', v_fila.oferta_ate) end,
    'aceite_versao', v_aceite,
    'reaceite_pendente', v_aceite is not null and v_vigente is not null and v_aceite < v_vigente);
end;
$$;

create function interno.resumo_convite(p_codigo text, p_perfil_id uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_codigo text := interno.normalizar_codigo(p_codigo);
  v_conv public.convite;
  b public.bolao;
  c public.concurso;
  o public.perfil;
  v_cont jsonb;
  v_disp int;
  v_comb public.combinado_versao;
begin
  select x.* into v_conv from public.convite x where x.codigo = v_codigo and x.finalidade = 'participacao';
  if not found then
    return pg_catalog.jsonb_build_object('situacao', 'inexistente');
  end if;
  select x.* into b from public.bolao x where x.id = v_conv.bolao_id;
  if b.estado = 'rascunho' then
    return pg_catalog.jsonb_build_object('situacao', 'inexistente');
  end if;
  if v_conv.revogado_em is not null or (v_conv.expira_em is not null and v_conv.expira_em <= pg_catalog.now()) then
    return pg_catalog.jsonb_build_object('situacao', 'revogado');
  end if;
  if b.estado <> 'aberto' then
    return pg_catalog.jsonb_build_object('situacao', 'ok',
      'bolao', pg_catalog.jsonb_build_object('nome', b.nome, 'estado', b.estado, 'fecha_em', b.fecha_em),
      'lotado', false);
  end if;

  select x.* into c from public.concurso x where x.id = b.concurso_id;
  select x.* into o from public.perfil x where x.id = b.organizador_id;
  v_cont := interno.contagens_cotas(b.id);
  v_disp := interno.cotas_disponiveis(b.id);
  select x.* into v_comb from public.combinado_versao x where x.bolao_id = b.id order by x.versao desc limit 1;

  return pg_catalog.jsonb_build_object(
    'situacao', 'ok',
    'bolao', pg_catalog.jsonb_build_object(
      'id', b.id, 'nome', b.nome, 'cor', b.cor, 'estado', b.estado,
      'concurso', pg_catalog.jsonb_build_object('numero', c.numero, 'nome', c.nome,
        'sorteio_previsto_em', c.sorteio_previsto_em, 'encerra_apostas_em', c.encerra_apostas_em),
      'organizador', pg_catalog.jsonb_build_object(
        'nome_curto', coalesce(o.nome_curto, pg_catalog.split_part(coalesce(o.nome, ''), ' ', 1)),
        'iniciais', interno.iniciais(coalesce(o.nome, o.nome_curto)),
        'verificado', o.verificado_em is not null),
      'cota_ct', b.cota_ct, 'total_cotas', b.total_cotas, 'max_por_pessoa', b.max_por_pessoa,
      'fecha_em', b.fecha_em, 'exige_aprovacao', b.exige_aprovacao),
    'contagens', pg_catalog.jsonb_build_object(
      'livres', (v_cont ->> 'livres')::int, 'reservadas', (v_cont ->> 'reservadas')::int,
      'pagas', (v_cont ->> 'pagas')::int, 'disponiveis', v_disp,
      'participantes', (select count(distinct x.titular_id)::int from public.cota x
                         where x.bolao_id = b.id and x.estado <> 'livre')),
    'lotado', v_disp < 1,
    'combinados', case when v_comb.id is null then null else pg_catalog.jsonb_build_object(
      'versao', v_comb.versao, 'hash_hex', pg_catalog.encode(v_comb.hash, 'hex'),
      'itens', v_comb.conteudo -> 'itens') end,
    'minha_situacao', interno.minha_situacao_convite(b.id, p_perfil_id));
end;
$$;

-- Quantas tentativas a chave já gastou na janela atual (sem contar esta).
create function interno.tentativas_na_janela(p_chave text, p_janela interval)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select l.contagem from interno.limite_tentativa l
                    where l.chave = p_chave
                      and l.janela_inicio = pg_catalog.date_bin(p_janela, pg_catalog.now(), timestamptz '2000-01-01 00:00+00')), 0);
$$;

-- Chamado pela Edge obter_convite com a chave de serviço (PostgREST não expõe `interno`). O usuário
-- vem do JWT validado na Edge (p_auth_id = sub, ou nulo); p_ip_hash é o SHA-256 do IP (nunca o IP).
-- Limites: 120 consultas por minuto; depois de 10 respostas inexistente/revogado em 10 minutos, o
-- IP fica bloqueado até a janela virar, inclusive para códigos certos (senão a varredura continua).
-- {"situacao":"limite"} → a Edge responde 429.
create function public.servico_obter_convite(p_codigo text, p_auth_id uuid, p_ip_hash text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid;
  v_resumo jsonb;
  v_ip text := coalesce(nullif(pg_catalog.btrim(p_ip_hash), ''), 'sem_ip');
begin
  if not interno.consumir_limite('convite:' || v_ip, 120, interval '1 minute') then
    return '{"situacao":"limite"}'::jsonb;
  end if;
  if interno.tentativas_na_janela('convite_erro:' || v_ip, interval '10 minutes') >= 10 then
    return '{"situacao":"limite"}'::jsonb;
  end if;
  if p_auth_id is not null then
    select p.id into v_perfil from public.perfil p where p.auth_id = p_auth_id;
  end if;
  v_resumo := interno.resumo_convite(p_codigo, v_perfil);
  if v_resumo ->> 'situacao' in ('inexistente', 'revogado') then
    perform interno.consumir_limite('convite_erro:' || v_ip, 10, interval '10 minutes');
  end if;
  return v_resumo;
end;
$$;

revoke execute on function interno.normalizar_codigo(text), interno.iniciais(text),
  interno.minha_situacao_convite(uuid, uuid), interno.resumo_convite(text, uuid),
  interno.tentativas_na_janela(text, interval)
  from public, anon, authenticated;
grant execute on function interno.resumo_convite(text, uuid), interno.normalizar_codigo(text) to service_role;
revoke execute on function public.servico_obter_convite(text, uuid, text) from public, anon, authenticated;
grant execute on function public.servico_obter_convite(text, uuid, text) to service_role;
