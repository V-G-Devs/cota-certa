-- F02.6/F02.7 (integração): bolao e bolao_papel vistos pelos papéis reais.
begin;
select plan(14);
\ir _apoio/F02_cenarios.psql
select testes.criar_bolao(:'estranho', 'aberto', 'Bolão do Estranho') as b2 \gset
select testes.dar_papel(:'b', :'bruno', 'participante');
select testes.dar_papel(:'b', :'ana', 'participante', false);
update public.bolao set semente_cifrada = '\xdeadbeef', compromisso_semente = extensions.digest('s', 'sha256') where id = :'b';
-- organizador
select testes.entrar_como(:'carlos');
select is(array(select id from public.bolao), array[:'b'::uuid], 'organizador vê só o próprio bolão');
select is((select nome from public.bolao where id = :'b'), 'Bolão da Firma 2026', 'lê colunas permitidas');
select is((select encode(compromisso_semente, 'hex') from public.bolao where id = :'b'), encode(extensions.digest('s', 'sha256'), 'hex'), 'compromisso publicado é legível');
select throws_ok($$ select * from public.bolao $$, '42501', null, 'select * barra por causa da semente');
select throws_ok(format($$ delete from public.bolao where id = %L $$, :'b'), '42501', null, 'organizador não apaga por DML');
select throws_ok(format($$ insert into public.bolao_papel (bolao_id, perfil_id, papel) values (%L, %L, 'coorganizador') $$, :'b', :'ana'), '42501', null, 'organizador não dá papel por DML');
-- participante ativo e inativo
select testes.entrar_como(:'bruno');
select is((select count(*) from public.bolao where id = :'b')::int, 1, 'participante ativo vê');
select is((select count(*) from public.bolao where id = :'b2')::int, 0, 'não vê bolão alheio');
select testes.entrar_como(:'ana');
select is((select count(*) from public.bolao)::int, 0, 'papel inativo não dá acesso');
-- sessão sem sub
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
select is((select count(*) from public.bolao)::int, 0, 'authenticated sem sub não vê nada');
-- anon
select testes.entrar_anonimo();
select throws_ok($$ select id from public.bolao $$, '42501', null, 'anon não lê bolão');
select throws_ok($$ select bolao_id from public.bolao_papel $$, '42501', null, 'anon não lê papéis');
-- service_role (Edge) lê a semente para montar a lista
select testes.entrar_servico();
select is((select encode(semente_cifrada, 'hex') from public.bolao where id = :'b'), 'deadbeef', 'service_role lê a semente');
select testes.sair();
select is((select count(*) from public.bolao_papel where bolao_id = :'b')::int, 3, 'papéis intactos');
select * from finish();
rollback;
