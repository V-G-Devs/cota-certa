-- F03.2: perfil criado e verificado a partir do Auth; nome curto.
begin;
select plan(14);
-- usuário novo do Auth (como o GoTrue grava: telefone sem "+", ainda não confirmado)
insert into auth.users (id, aud, role, phone) values ('00000000-0000-0000-0000-0000000000f1', 'authenticated', 'authenticated', '5569999990009');
select is((select count(*) from public.perfil where auth_id = '00000000-0000-0000-0000-0000000000f1')::int, 1, 'perfil criado com o usuário');
select is((select verificado_em from public.perfil where auth_id = '00000000-0000-0000-0000-0000000000f1'), null, 'sem confirmação, sem verificado_em');
select is((select status from public.perfil where auth_id = '00000000-0000-0000-0000-0000000000f1'), 'ativo', 'perfil nasce ativo');
update auth.users set phone_confirmed_at = '2026-12-26 10:00-03' where id = '00000000-0000-0000-0000-0000000000f1';
select is((select verificado_em from public.perfil where auth_id = '00000000-0000-0000-0000-0000000000f1'), '2026-12-26 10:00-03'::timestamptz, 'confirmação copiada');
-- outra coluna do auth.users não mexe no perfil
update auth.users set last_sign_in_at = now() where id = '00000000-0000-0000-0000-0000000000f1';
select is((select verificado_em from public.perfil where auth_id = '00000000-0000-0000-0000-0000000000f1'), '2026-12-26 10:00-03'::timestamptz, 'outras colunas não alteram o perfil');
-- usuário já confirmado na criação (verifyOtp de quem nunca entrou)
insert into auth.users (id, aud, role, phone, phone_confirmed_at) values ('00000000-0000-0000-0000-0000000000f2', 'authenticated', 'authenticated', '5569999990010', '2026-12-26 11:00-03');
select is((select verificado_em from public.perfil where auth_id = '00000000-0000-0000-0000-0000000000f2'), '2026-12-26 11:00-03'::timestamptz, 'criado já confirmado');
-- apoio de teste ajustado: criar_usuario preenche o perfil criado pelo trigger
select testes.criar_usuario('+5569999990011', 'Ana Paula Souza') as ana \gset
select is((select nome from public.perfil where id = :'ana'), 'Ana Paula Souza', 'criar_usuario grava o nome no perfil do trigger');
select is((select nome_curto from public.perfil where id = :'ana'), 'Ana', 'criar_usuario mantém o primeiro nome como nome curto (apoio da F02)');
-- nome curto
select is(interno.nome_curto_de('  Carlos   A.  Silva '), 'Carlos S.');
select is(interno.nome_curto_de('Bruno'), 'Bruno');
select is(interno.nome_curto_de(null), null, 'nome nulo → nulo');
select ok(char_length(interno.nome_curto_de('Maximiliano Bartolomeu Albuquerque')) <= 20, 'no máximo 20 caracteres');
select ok(prosecdef and proconfig @> array['search_path=""'], 'trigger definer com search_path vazio')
  from pg_proc where oid = 'interno.sincronizar_perfil_auth()'::regprocedure;
select ok(not has_function_privilege('authenticated', 'interno.nome_curto_de(text)', 'EXECUTE'), 'nome_curto_de fechado ao cliente');
select * from finish();
rollback;
