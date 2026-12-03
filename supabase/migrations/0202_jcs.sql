-- F02.2: JSON canônico (RFC 8785, JCS) no banco, igual ao `canonicalizar` do F01 (TS e Dart).
-- Nunca use jsonb::text para hash: ele ordena chaves por tamanho e põe espaços (Review Focus 1).
-- Números: só inteiros com módulo <= 2^53-1, para TS/Dart/Postgres escreverem os mesmos bytes
-- (Review Focus 2); qualquer outro número → jcs_valor_invalido.

create function interno.jcs(p_valor jsonb)
returns text
language plpgsql
immutable
strict
parallel safe
set search_path = ''
as $$
declare
  v_tipo text := pg_catalog.jsonb_typeof(p_valor);
  v_num numeric;
  v_partes text[];
begin
  if v_tipo = 'object' then
    -- chaves snake_case ASCII: ordem de bytes ("C") = ordem de unidades UTF-16 da RFC
    select pg_catalog.array_agg(pg_catalog.to_json(e.key)::text || ':' || interno.jcs(e.value) order by e.key collate "C")
      into v_partes
      from pg_catalog.jsonb_each(p_valor) as e;
    return '{' || coalesce(pg_catalog.array_to_string(v_partes, ','), '') || '}';
  elsif v_tipo = 'array' then
    select pg_catalog.array_agg(interno.jcs(a.valor) order by a.ordem)
      into v_partes
      from pg_catalog.jsonb_array_elements(p_valor) with ordinality as a(valor, ordem);
    return '[' || coalesce(pg_catalog.array_to_string(v_partes, ','), '') || ']';
  elsif v_tipo = 'string' then
    -- escapes curtos e \u00xx minúsculo, como a RFC 8785
    return pg_catalog.to_json(p_valor #>> '{}')::text;
  elsif v_tipo = 'number' then
    v_num := (p_valor #>> '{}')::numeric;
    if v_num <> pg_catalog.trunc(v_num) or pg_catalog.abs(v_num) > 9007199254740991 then
      perform interno.falhar('jcs_valor_invalido', 'número fora do domínio canônico: ' || (p_valor #>> '{}'));
    end if;
    return (v_num::bigint)::text;
  elsif v_tipo = 'boolean' then
    return case when (p_valor #>> '{}')::boolean then 'true' else 'false' end;
  else
    return 'null';
  end if;
end;
$$;

revoke execute on function interno.jcs(jsonb) from public, anon, authenticated;
