-- F03.4: ler_minha_conta, atualizar_perfil com revisão e recursos do login (unitário).
begin;
select plan(8);
select testes.criar_usuario('+5569999990002') as bruno \gset
select testes.entrar_como(:'bruno');
select is(public.ler_minha_conta()->>'telefone', '+5569999990002');
select is((public.ler_minha_conta()->>'aceites_pendentes')::boolean, true);
select is(public.atualizar_perfil('  Bruno   Lima ', null, 1)->>'nome_curto', 'Bruno L.');
select is((public.ler_minha_conta()->>'revisao')::int, 2);
select throws_ok($$ select public.atualizar_perfil('Bruno Lima', null, 1) $$, 'P0001', 'revisao_conflito');
select throws_ok($$ select public.atualizar_perfil('Bo', null, 2) $$, 'P0001', 'nome_invalido');
select throws_ok($$ select public.atualizar_perfil('Bruno Lima', 'B', 2) $$, 'P0001', 'nome_curto_invalido');
select testes.entrar_anonimo();
select is(public.ler_recursos_login(), '{"otp_whatsapp": false}'::jsonb, 'WhatsApp desligado no seed (flags da F02)');
select testes.sair();
select * from finish();
rollback;
