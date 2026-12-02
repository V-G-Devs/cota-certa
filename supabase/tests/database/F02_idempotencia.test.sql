-- F02.9: comandos idempotentes por ator, escopo e chave (unitário).
begin;
select plan(24);
\ir _apoio/F02_cenarios.psql
-- asserções do plano
select testes.definir_claims(:'bruno');
select is(public.executar_idempotente('chave-0001', 'reservar_cotas:b1'), true);
select is(public.executar_idempotente('chave-0001', 'reservar_cotas:b1'), false);
select is(public.executar_idempotente('chave-0001', 'reservar_cotas:b2'), true, 'outro escopo');
select is(public.executar_idempotente('chave-0002', 'x', '{"qtd":2}'), true);
select is(public.executar_idempotente('chave-0002', 'x', '{"qtd":2}'), false);
select throws_ok($$ select public.executar_idempotente('chave-0002', 'x', '{"qtd":3}') $$, 'P0001', 'idempotencia_conflito');
select interno.gravar_resultado_comando('chave-0002', 'x', '{"reserva_id":"r1"}');
select is(interno.resultado_comando('chave-0002', 'x'), '{"reserva_id":"r1"}'::jsonb);
select testes.definir_claims(:'estranho');
select is(public.executar_idempotente('chave-0001', 'reservar_cotas:b1'), true, 'outro ator');
-- demais casos
select is(interno.resultado_comando('chave-0002', 'x'), null::jsonb, 'resultado é por ator');
select is(interno.resultado_comando('chave-0001', 'reservar_cotas:b1'), null::jsonb, 'sem resultado gravado ainda');
select is(public.executar_idempotente('chave-0003', 'y', '{"b":2,"a":[1,2]}'), true);
select is(public.executar_idempotente('chave-0003', 'y', '{"a":[1,2],"b":2}'), false, 'mesma entrada em outra ordem de chaves');
select throws_ok($$ select public.executar_idempotente('chave-0003', 'y', '{"a":[2,1],"b":2}') $$, 'P0001', 'idempotencia_conflito', 'ordem de array importa');
select is((select entrada_hash from public.comando_idempotente where chave = 'chave-0003'),
  extensions.digest(convert_to('{"a":[1,2],"b":2}', 'UTF8'), 'sha256'), 'entrada_hash = sha256(jcs(entrada))');
select is(public.executar_idempotente('chave-0004', 'z'), true);
select throws_ok($$ select public.executar_idempotente('chave-0004', 'z', '{"qtd":1}') $$, 'P0001', 'idempotencia_conflito', 'sem entrada e depois com entrada é conflito');
select throws_ok($$ select public.executar_idempotente('chave-0005', 'z', '{"v":1.5}') $$, 'P0001', 'jcs_valor_invalido');
select throws_ok($$ select public.executar_idempotente('curta', 'z') $$, '23514', null, 'chave com menos de 8 caracteres');
select throws_ok($$ select interno.gravar_resultado_comando('chave-nao-registrada', 'z', '{}') $$, 'P0001', 'comando_inexistente', 'gravar sem ter executado');
-- serviço (sem sessão): ator nulo, separado dos usuários
select set_config('request.jwt.claims', '', true);
select is(public.executar_idempotente('chave-0001', 'reservar_cotas:b1'), true, 'serviço é outro ator');
select is(public.executar_idempotente('chave-0001', 'reservar_cotas:b1'), false, 'serviço repete');
select is((select count(*) from public.comando_idempotente where ator_ref is null)::int, 1, 'nulls not distinct: uma linha do serviço');
-- fechado ao cliente
select ok((select relrowsecurity from pg_class where oid = 'public.comando_idempotente'::regclass)
  and not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'comando_idempotente'), 'RLS sem política');
select ok(not has_function_privilege('authenticated', 'public.executar_idempotente(text,text)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.executar_idempotente(text,text,jsonb)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.executar_idempotente(text,text,jsonb)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'interno.gravar_resultado_comando(text,text,jsonb)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'interno.resultado_comando(text,text)', 'EXECUTE'), 'funções fechadas ao cliente');
select * from finish();
rollback;
