-- F11 (revisão): conferência de um jogo no banco numa função só, espelho de conferirJogo/contagensPorFaixa
-- do domínio TS (_shared/dominio/conferencia.ts), conferida pelos vetores de vetores/conferencia.json
-- (F11_conferencia_vetores.test.sql). aplicar_resultado passa a usá-la (1108).
-- contagens[j] = C(k, j) * C(n - k, 6 - j) para j = 6 (sena), 5 (quina), 4 (quadra).

create function interno.contagens_jogo(p_dezenas smallint[], p_sorteadas smallint[])
returns jsonb
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_n int;
  v_k int;
begin
  if p_sorteadas is null
     or pg_catalog.cardinality(p_sorteadas) <> 6
     or (select pg_catalog.count(distinct d) from pg_catalog.unnest(p_sorteadas) d where d between 1 and 60) <> 6 then
    perform interno.falhar('dezenas_invalidas', 'sorteadas');
  end if;

  v_n := coalesce(pg_catalog.cardinality(p_dezenas), 0);
  if v_n < 6
     or (select pg_catalog.count(distinct d) from pg_catalog.unnest(p_dezenas) d where d between 1 and 60) <> v_n then
    perform interno.falhar('dezenas_invalidas', 'jogo');
  end if;

  select pg_catalog.count(*)::int
    into v_k
    from pg_catalog.unnest(p_dezenas) d
   where d = any (p_sorteadas);

  return pg_catalog.jsonb_build_object(
    'acertos', v_k,
    'sena', interno.combinacoes(v_k, 6) * interno.combinacoes(v_n - v_k, 0),
    'quina', interno.combinacoes(v_k, 5) * interno.combinacoes(v_n - v_k, 1),
    'quadra', interno.combinacoes(v_k, 4) * interno.combinacoes(v_n - v_k, 2)
  );
end;
$$;

revoke execute on function interno.contagens_jogo(smallint[], smallint[]) from public, anon, authenticated;
grant execute on function interno.contagens_jogo(smallint[], smallint[]) to service_role;
