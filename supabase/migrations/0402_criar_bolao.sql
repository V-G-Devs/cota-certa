-- F04.2: criar_bolao (rascunho com os padrões da Virada, D-14.7), concursos disponíveis e código do
-- convite. Conta apta (F03) e gancho de suspensão (F02) antes de qualquer escrita.

-- Maiúsculas sem acento, só A–Z e espaço (para o prefixo do código).
create function interno.sem_acento_maiusculo(p_texto text)
returns text
language sql
immutable
set search_path = ''
as $$
  select pg_catalog.upper(pg_catalog.translate(coalesce(p_texto, ''),
    'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ',
    'aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN'));
$$;

-- Primeira palavra com 3+ letras que não seja de enchimento, até 5 letras; padrão BOLAO.
create function interno.prefixo_codigo(p_nome text)
returns text
language sql
immutable
set search_path = ''
as $$
  select coalesce((
    select pg_catalog.left(p.palavra, 5)
      from pg_catalog.regexp_split_to_table(interno.sem_acento_maiusculo(p_nome), '[^A-Z]+') with ordinality as p(palavra, ordem)
     where pg_catalog.char_length(p.palavra) >= 3
       and p.palavra <> all (array['BOLAO', 'DA', 'DE', 'DO', 'DAS', 'DOS', 'E', 'MEGA', 'VIRADA'])
     order by p.ordem
     limit 1), 'BOLAO');
$$;

-- Prefixo + 4 caracteres de um alfabeto de 32 sem 0/1/I/O (byte mod 32: sem viés). Repete em colisão.
create function interno.gerar_codigo_convite(p_nome text)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  c_alfabeto constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  v_prefixo text := interno.prefixo_codigo(p_nome);
  v_bytes bytea;
  v_codigo text;
begin
  loop
    v_bytes := extensions.gen_random_bytes(4);
    v_codigo := v_prefixo;
    for i in 0..3 loop
      v_codigo := v_codigo || pg_catalog.substr(c_alfabeto, (pg_catalog.get_byte(v_bytes, i) % 32) + 1, 1);
    end loop;
    exit when not exists (select 1 from public.convite c where c.codigo = v_codigo);
  end loop;
  return v_codigo;
end;
$$;

-- Concursos que aceitam bolão agora, com o padrão e o teto do fechamento da configuração vigente.
create function public.listar_concursos_disponiveis()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_itens jsonb := '[]'::jsonb;
  r record;
  v_regras jsonb;
begin
  perform interno.perfil_atual();
  for r in
    select c.* from public.concurso c
     where c.status = 'aberto' and c.encerra_apostas_em > pg_catalog.now()
       and exists (select 1 from public.config_loteria cl
                    where cl.modalidade = c.modalidade and cl.estado = 'publicada' and cl.vigencia @> pg_catalog.now())
     order by c.sorteio_previsto_em, c.numero
  loop
    v_regras := interno.regras_concurso(r.id);
    v_itens := v_itens || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'id', r.id, 'numero', r.numero, 'nome', r.nome, 'modalidade', r.modalidade,
      'sorteio_previsto_em', r.sorteio_previsto_em,
      'fechamento_padrao', v_regras -> 'fechamento_padrao',
      'fechamento_maximo', v_regras -> 'fechamento_maximo'));
  end loop;
  return v_itens;
end;
$$;

comment on function public.listar_concursos_disponiveis() is 'rpc:autenticado';

create function public.criar_bolao(p_nome text, p_concurso_id uuid, p_cor text, p_chave_idempotencia text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_nome text := pg_catalog.btrim(coalesce(p_nome, ''));
  v_concurso public.concurso;
  v_regras jsonb;
  v_fecha timestamptz;
  v_id uuid;
  v_codigo text;
  v_resultado jsonb;
begin
  perform interno.exigir_conta_apta(v_perfil);
  perform interno.exigir_sem_suspensao(v_perfil, null);
  if p_chave_idempotencia is null or pg_catalog.char_length(p_chave_idempotencia) not between 8 and 200 then
    perform interno.falhar('chave_invalida');
  end if;
  if not public.executar_idempotente(p_chave_idempotencia, 'criar_bolao',
       pg_catalog.jsonb_build_object('nome', v_nome, 'concurso_id', p_concurso_id::text, 'cor', p_cor)) then
    return interno.resultado_comando(p_chave_idempotencia, 'criar_bolao');
  end if;

  select c.* into v_concurso from public.concurso c
   where c.id = p_concurso_id and c.status = 'aberto' and c.encerra_apostas_em > pg_catalog.now();
  if not found then
    perform interno.falhar('concurso_indisponivel');
  end if;
  v_regras := interno.regras_concurso(p_concurso_id);

  if pg_catalog.char_length(v_nome) not between (v_regras ->> 'nome_min')::int and (v_regras ->> 'nome_max')::int then
    perform interno.falhar('nome_bolao_invalido');
  end if;
  if p_cor is null or p_cor <> all (array['floresta', 'esmeralda', 'ouro', 'menta']) then
    perform interno.falhar('cor_invalida');
  end if;

  v_fecha := (v_regras ->> 'fechamento_padrao')::timestamptz;
  insert into public.bolao (organizador_id, concurso_id, nome, cor, estado, tipo, canal_registro, modo_pix,
    modo_numeros, formato, cota_ct, total_cotas, max_por_pessoa, exige_aprovacao, fecha_em, conciliacao_ate,
    selo_limite_em)
  values (v_perfil, p_concurso_id, v_nome, p_cor, 'rascunho', 'amigos', 'loterica', 'simples',
    'sugestoes', 'so6', (v_regras ->> 'cota_padrao_ct')::bigint, (v_regras ->> 'total_cotas_padrao')::int,
    (v_regras ->> 'max_por_pessoa_padrao')::int, false, v_fecha,
    v_fecha + (v_regras ->> 'conciliacao')::interval, v_fecha + (v_regras ->> 'selo')::interval)
  returning id into v_id;

  insert into public.bolao_papel (bolao_id, perfil_id, papel, ativo) values (v_id, v_perfil, 'organizador', true);

  v_codigo := interno.gerar_codigo_convite(v_nome);
  insert into public.convite (bolao_id, codigo, finalidade) values (v_id, v_codigo, 'participacao');

  perform public.registrar_evento(v_id, 'bolao_criado', v_perfil, pg_catalog.jsonb_build_object('concurso', v_concurso.numero));

  v_resultado := pg_catalog.jsonb_build_object('bolao_id', v_id, 'codigo', v_codigo);
  perform interno.gravar_resultado_comando(p_chave_idempotencia, 'criar_bolao', v_resultado);
  return v_resultado;
end;
$$;

comment on function public.criar_bolao(text, uuid, text, text) is 'rpc:autenticado';

revoke execute on function interno.sem_acento_maiusculo(text), interno.prefixo_codigo(text), interno.gerar_codigo_convite(text)
  from public, anon, authenticated;
revoke execute on function public.listar_concursos_disponiveis(), public.criar_bolao(text, uuid, text, text)
  from public, anon, authenticated;
grant execute on function public.listar_concursos_disponiveis(), public.criar_bolao(text, uuid, text, text) to authenticated;
