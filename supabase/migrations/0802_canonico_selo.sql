-- F08.2: forma canônica da lista (lista-v1) e da entrada do fechamento (entrada-v1) no banco,
-- conferidas byte a byte pelos vetores de ouro (vetores/selo.json e vetores/semente.json).
-- Nunca usa jsonb::text (reordenação/espaços); concatenação explícita em RFC 8785 (JCS).

create function interno.codigo_publico(p_hash bytea)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_hex text;
begin
  if p_hash is null or pg_catalog.octet_length(p_hash) < 4 then
    perform interno.falhar('hash_invalido');
  end if;
  v_hex := pg_catalog.upper(pg_catalog.encode(p_hash, 'hex'));
  return pg_catalog.substr(v_hex, 1, 4) || '-' || pg_catalog.substr(v_hex, 5, 4);
end;
$$;

-- Semente decifrada do bolão (D-13.12). Nunca gravar em log.
create function interno.semente_do_bolao(p_bolao_id uuid)
returns bytea
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_cifrada bytea;
  v_hex text;
begin
  select b.semente_cifrada into v_cifrada
    from public.bolao b
   where b.id = p_bolao_id;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;
  if v_cifrada is null then
    perform interno.falhar('cifra_indisponivel', 'semente_ausente');
  end if;
  v_hex := interno.decifrar(v_cifrada);
  return pg_catalog.decode(v_hex, 'hex');
end;
$$;

-- JSON canônico RFC 8785 (lista-v1) de esquema fixo, chaves em ordem lexicográfica, sem espaços:
-- bolao_id, concurso, config_versao, formato, jogos [{custo_ct, dezenas, ordem}], selada_em, v.
create function interno.canonico_lista_v1(p_lista_id uuid, p_selada_em timestamptz)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_lista public.lista_jogos;
  v_bolao public.bolao;
  v_concurso_num int;
  v_config_versao int;
  v_selada_utc text;
  v_jogos_json text;
begin
  if p_selada_em is null then
    perform interno.falhar('data_invalida');
  end if;

  select l.* into v_lista
    from public.lista_jogos l
   where l.id = p_lista_id;
  if not found then
    perform interno.falhar('lista_inexistente');
  end if;

  select b.* into v_bolao
    from public.bolao b
   where b.id = v_lista.bolao_id;

  select c.numero into v_concurso_num
    from public.concurso c
   where c.id = v_bolao.concurso_id;

  v_config_versao := (public.config_vigente(v_bolao.id)).versao;
  v_selada_utc := pg_catalog.to_char(p_selada_em at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"');

  select coalesce(
           pg_catalog.string_agg(
             '{"custo_ct":' || j.custo_ct::text
             || ',"dezenas":[' || (
               select pg_catalog.string_agg(d::text, ',' order by d)
                 from pg_catalog.unnest(j.dezenas) as d
             )
             || '],"ordem":' || j.ordem::text || '}',
             ',' order by j.ordem
           ),
           ''
         )
    into v_jogos_json
    from public.jogo j
   where j.lista_id = p_lista_id;

  return '{"bolao_id":"' || pg_catalog.lower(v_bolao.id::text)
      || '","concurso":' || v_concurso_num::text
      || ',"config_versao":' || v_config_versao::text
      || ',"formato":"' || v_lista.formato
      || '","jogos":[' || v_jogos_json
      || '],"selada_em":"' || v_selada_utc
      || '","v":"lista-v1"}';
end;
$$;

-- JSON canônico da entrada do fechamento (entrada-v1), sem semente (D-13.12, reconciliação item 32):
-- {"compromisso":"<hex>","formato":"<formato>","modo_numeros":"<modo>","ranking":[[dezena,votos],...],"v":"entrada-v1"}
create function interno.canonico_entrada_v1(p_bolao_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_bolao public.bolao;
  v_ranking jsonb;
  v_ranking_json text;
begin
  select b.* into v_bolao
    from public.bolao b
   where b.id = p_bolao_id;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;
  if v_bolao.compromisso_semente is null then
    perform interno.falhar('estado_invalido', 'compromisso_semente_ausente');
  end if;

  v_ranking := interno.ranking_sugestoes(p_bolao_id);

  select coalesce(
           pg_catalog.string_agg(
             '[' || (elem ->> 'dezena') || ',' || (elem ->> 'votos') || ']',
             ',' order by (elem ->> 'dezena')::int asc
           ),
           ''
         )
    into v_ranking_json
    from pg_catalog.jsonb_array_elements(v_ranking) as elem;

  return '{"compromisso":"' || pg_catalog.encode(v_bolao.compromisso_semente, 'hex')
      || '","formato":"' || v_bolao.formato
      || '","modo_numeros":"' || v_bolao.modo_numeros
      || '","ranking":[' || v_ranking_json
      || '],"v":"entrada-v1"}';
end;
$$;

revoke execute on function
  interno.codigo_publico(bytea),
  interno.semente_do_bolao(uuid),
  interno.canonico_lista_v1(uuid, timestamptz),
  interno.canonico_entrada_v1(uuid)
  from public, anon, authenticated, service_role;

grant execute on function
  interno.codigo_publico(bytea),
  interno.canonico_lista_v1(uuid, timestamptz),
  interno.canonico_entrada_v1(uuid)
  to service_role;
