-- F02.3 (integração): perfil visto pelos papéis reais anon, authenticated e service_role.
begin;
select plan(9);
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
-- authenticated: só a própria linha, sem escrita
select testes.entrar_como(:'bruno');
select is(array(select id from public.perfil), array[:'bruno'::uuid], 'Bruno vê só o próprio perfil');
select is((select count(*) from public.perfil where id = :'carlos')::int, 0, 'Bruno não vê o perfil do Carlos nem pelo id');
select throws_ok(format($$ delete from public.perfil where id = %L $$, :'bruno'), '42501', null, 'cliente não apaga o próprio perfil');
select throws_ok($$ select interno.perfil_atual() $$, '42501', null, 'cliente não chama interno.perfil_atual');
-- sessão sem sub (JWT anônimo com papel authenticated) não vê nada
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
select is((select count(*) from public.perfil)::int, 0, 'sem sub, nenhuma linha');
-- anon
select testes.entrar_anonimo();
select throws_ok($$ select * from public.perfil $$, '42501', null, 'anon não lê perfil');
-- service_role (Edge): lê tudo (bypass RLS)
select testes.entrar_servico();
select ok((select count(*) from public.perfil where id in (:'carlos', :'bruno')) = 2, 'service_role lê os perfis');
select testes.sair();
-- de volta ao dono: as alterações do cliente não aconteceram
select is((select count(*) from public.perfil where id in (:'carlos', :'bruno'))::int, 2, 'perfis intactos');
select is(current_user::text, 'postgres', 'testes.sair volta ao papel da sessão');
select * from finish();
rollback;
