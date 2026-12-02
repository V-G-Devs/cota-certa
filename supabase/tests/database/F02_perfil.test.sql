-- F02.3: tabela perfil e ator da sessão (unitário).
begin;
select plan(19);
select has_table('public'::name, 'perfil'::name);
select ok((select relrowsecurity from pg_class where oid = 'public.perfil'::regclass), 'RLS ligada');
select columns_are('public', 'perfil', array['id','auth_id','nome','nome_curto','verificado_em','status','revisao','criado_em','atualizado_em']);
select col_is_pk('public', 'perfil', 'id', 'id é a PK');
select col_is_unique('public', 'perfil', array['auth_id'], 'auth_id único');
select col_default_is('public', 'perfil', 'status', 'ativo'::text, 'status padrão ativo');
select fk_ok('public', 'perfil', 'auth_id', 'auth', 'users', 'id');
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
select testes.definir_claims(:'carlos');
select is(interno.perfil_atual(), :'carlos'::uuid, 'perfil_atual = perfil do sub do JWT');
select set_config('request.jwt.claims', '', true);
select throws_ok($$ select interno.perfil_atual() $$, 'P0001', 'nao_autenticado');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000beef","role":"authenticated"}', true);
select throws_ok($$ select interno.perfil_atual() $$, 'P0001', 'perfil_inexistente', 'sessão sem perfil');
select set_config('request.jwt.claims', '', true);
select throws_ok(format($$ update public.perfil set status = 'banido' where id = %L $$, :'carlos'), '23514', null, 'status fora da lista');
-- atualizado_em por trigger
update public.perfil set atualizado_em = '2000-01-01' where id = :'carlos';
select ok((select atualizado_em > '2000-01-01' from public.perfil where id = :'carlos'), 'trigger grava atualizado_em = now()');
-- mapeamento removível: apagar auth.users zera auth_id e mantém o perfil (04, fluxo 2)
delete from auth.users where id = (select auth_id from public.perfil where id = :'bruno');
select is((select auth_id from public.perfil where id = :'bruno'), null::uuid, 'auth_id vira null ao apagar a conta de login');
select ok(prosecdef and proconfig @> array['search_path=""'] and provolatile = 's', 'perfil_atual: definer, stable, search_path vazio')
  from pg_proc where oid = 'interno.perfil_atual()'::regprocedure;
select ok(not has_function_privilege('authenticated', 'interno.perfil_atual()', 'EXECUTE')
  and not has_function_privilege('anon', 'interno.perfil_atual()', 'EXECUTE'), 'perfil_atual fechada ao cliente');
select ok(not has_table_privilege('anon', 'public.perfil', 'SELECT'), 'anon não lê perfil');
-- RLS como authenticated
select testes.entrar_como(:'carlos');
select is((select count(*) from public.perfil)::int, 1, 'só vê o próprio perfil');
select throws_ok($$ update public.perfil set nome = 'x' $$, '42501');
select throws_ok($$ insert into public.perfil (nome) values ('x') $$, '42501', null, 'cliente não cria perfil');
select testes.sair();
select * from finish();
rollback;
