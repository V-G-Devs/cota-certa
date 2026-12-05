-- F02.7: travar_bolao, exigir_papel e tem_papel (unitário). Review Focus 7.
begin;
select plan(27);
\ir _apoio/F02_cenarios.psql
select testes.dar_papel(:'b', :'ana', 'coorganizador');
select testes.dar_papel(:'b', :'bruno', 'participante', false);
-- asserções do plano
select is((public.travar_bolao(:'b')).id, :'b'::uuid);
select throws_ok($$ select public.travar_bolao('00000000-0000-0000-0000-00000000dead') $$, 'P0001', 'bolao_inexistente');
select testes.definir_claims(:'carlos');
select lives_ok(format($$ select public.exigir_papel(%L, array['organizador']) $$, :'b'));
select testes.definir_claims(:'ana');
select throws_ok(format($$ select public.exigir_papel(%L, array['organizador']) $$, :'b'), 'P0001', 'sem_permissao', 'co-organizador não é organizador');
select lives_ok(format($$ select public.exigir_papel(%L, array['organizador','coorganizador']) $$, :'b'));
select testes.definir_claims(:'bruno');
select throws_ok(format($$ select public.exigir_papel(%L, array['participante']) $$, :'b'), 'P0001', 'sem_permissao', 'papel inativo não vale');
select throws_ok(format($$ select public.exigir_papel(%L, array['dono']) $$, :'b'), 'P0001', 'papel_invalido');
select set_config('request.jwt.claims', '', true);
select throws_ok(format($$ select public.exigir_papel(%L, array['organizador']) $$, :'b'), 'P0001', 'nao_autenticado');
select ok(pg_get_functiondef('public.travar_bolao(uuid)'::regprocedure) ~* 'for update', 'trava a linha');
select testes.entrar_como(:'carlos');
select is((select count(*) from public.bolao_papel)::int, 3, 'organizador vê todos os papéis do bolão');
select testes.sair();
-- exigir_papel: demais casos
select testes.definir_claims(:'carlos');
select throws_ok($$ select public.exigir_papel('00000000-0000-0000-0000-00000000dead', array['organizador']) $$, 'P0001', 'bolao_inexistente');
select throws_ok(format($$ select public.exigir_papel(%L, array[]::text[]) $$, :'b'), 'P0001', 'papel_invalido', 'lista vazia');
select throws_ok(format($$ select public.exigir_papel(%L, array['co_organizador']) $$, :'b'), 'P0001', 'papel_invalido', 'coorganizador sem sublinhado');
select testes.definir_claims(:'estranho');
select throws_ok(format($$ select public.exigir_papel(%L, array['organizador','coorganizador','participante']) $$, :'b'), 'P0001', 'sem_permissao', 'estranho');
select throws_ok(format($$ select public.exigir_papel(%L, array['equipe']) $$, :'b'), 'P0001', 'sem_permissao', 'estranho não é equipe');
-- tem_papel
select testes.definir_claims(:'carlos');
select is(interno.tem_papel(:'b', array['organizador']), true, 'tem_papel organizador');
select is(interno.tem_papel(:'b', array['participante']), false, 'organizador não é participante');
select testes.definir_claims(:'bruno');
select is(interno.tem_papel(:'b', array['participante']), false, 'tem_papel ignora papel inativo');
select set_config('request.jwt.claims', '', true);
select is(interno.tem_papel(:'b', array['organizador']), false, 'sem sessão: falso, não lança');
-- propriedades e privilégios (Review Focus 7)
select ok(bool_and(prosecdef and proconfig @> array['search_path=""']), 'definer com search_path vazio')
  from pg_proc where oid in ('public.travar_bolao(uuid)'::regprocedure, 'public.exigir_papel(uuid,text[])'::regprocedure,
    'interno.tem_papel(uuid,text[])'::regprocedure, 'interno.eh_equipe()'::regprocedure,
    'interno.exigir_papel_equipe(text)'::regprocedure, 'interno.exigir_papel_equipe(uuid,text)'::regprocedure,
    'interno.exigir_sem_suspensao(uuid,uuid)'::regprocedure);
select is((select provolatile::text from pg_proc where oid = 'interno.tem_papel(uuid,text[])'::regprocedure), 's', 'tem_papel stable');
select ok(not has_function_privilege('authenticated', 'public.travar_bolao(uuid)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.travar_bolao(uuid)', 'EXECUTE'), 'travar_bolao fechada ao cliente');
select ok(not has_function_privilege('authenticated', 'public.exigir_papel(uuid,text[])', 'EXECUTE')
  and not has_function_privilege('anon', 'public.exigir_papel(uuid,text[])', 'EXECUTE'), 'exigir_papel fechada ao cliente');
select ok(has_function_privilege('authenticated', 'public.tem_papel(uuid,text[])', 'EXECUTE')
  and not has_function_privilege('authenticated', 'interno.tem_papel(uuid,text[])', 'EXECUTE'), 'F17: RLS usa RPC publica sem EXECUTE interno');
select ok(not has_function_privilege('anon', 'interno.tem_papel(uuid,text[])', 'EXECUTE'), 'tem_papel não executável por anon');
select ok((select bool_and(qual ~ 'tem_papel') from pg_policies where schemaname = 'public' and tablename in ('bolao') ), 'política de bolao preserva tem_papel');
select is((select count(*) from pg_policies where schemaname = 'public' and tablename = 'bolao_papel' and policyname = 'bolao_papel_organizador')::int, 1, 'política do organizador em bolao_papel');
select * from finish();
rollback;
