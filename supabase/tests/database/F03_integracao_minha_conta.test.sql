-- F03.4 (integração): papéis reais, formato completo de ler_minha_conta, telefone do GoTrue,
-- conta em exclusão e flag otp_whatsapp ligada por nova versão da configuração.
begin;
\ir _apoio/F03_cenarios.psql
select plan(16);
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
-- usuário como o GoTrue grava (telefone sem "+")
insert into auth.users (id, aud, role, phone, phone_confirmed_at) values ('00000000-0000-0000-0000-0000000000f3', 'authenticated', 'authenticated', '5569900000001', now());
select id as gotrue from public.perfil where auth_id = '00000000-0000-0000-0000-0000000000f3' \gset
select testes.entrar_como(:'gotrue');
select is(public.ler_minha_conta()->>'telefone', '+5569900000001', 'telefone do GoTrue sai em E.164 com +');
select is(public.ler_minha_conta()->>'nome', null, 'conta nova sem nome');
select is((public.ler_minha_conta()->>'ja_aceitou')::boolean, false, 'nunca aceitou');
select testes.entrar_como(:'carlos');
select is((select array_agg(k order by k) from jsonb_object_keys(public.ler_minha_conta()) k),
  array['aceites_pendentes','ja_aceitou','nome','nome_curto','pedido_privacidade','perfil_id','revisao','status','telefone','verificado_em'],
  'chaves de ler_minha_conta');
select is(public.ler_minha_conta()->>'perfil_id', :'carlos', 'perfil_id do próprio');
select is(public.ler_minha_conta()->'pedido_privacidade', 'null'::jsonb, 'sem pedido de privacidade');
select is(public.atualizar_perfil('Carlos Alberto Silva', 'Carlão', 1)->>'nome_curto', 'Carlão', 'nome curto escolhido');
select is(public.ler_minha_conta()->>'nome', 'Carlos Alberto Silva', 'nome salvo');
select testes.sair();
select testes.aceitar_documentos(:'carlos');
select testes.entrar_como(:'carlos');
select is((public.ler_minha_conta()->>'aceites_pendentes')::boolean, false, 'aceitou → sem pendência');
select is((public.ler_minha_conta()->>'ja_aceitou')::boolean, true, 'ja_aceitou');
select testes.sair();
update public.perfil set status = 'exclusao_solicitada' where id = :'carlos';
select testes.entrar_como(:'carlos');
select throws_ok($$ select public.atualizar_perfil('Carlos Silva', null, 2) $$, 'P0001', 'conta_em_exclusao');
select testes.entrar_anonimo();
select throws_ok($$ select public.ler_minha_conta() $$, '42501', null, 'anon não lê conta');
select throws_ok($$ select public.atualizar_perfil('Carlos Silva', null, 2) $$, '42501', null, 'anon não edita');
select testes.sair();
-- sem sessão como authenticated (claims sem sub)
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$ select public.ler_minha_conta() $$, 'P0001', 'nao_autenticado');
select testes.sair();
-- sem configuração vigente → false (v1 fechada em now(); o intervalo [) não inclui now())
update public.config_loteria set vigencia = tstzrange(lower(vigencia), now()) where modalidade = 'megasena' and versao = 1;
select testes.entrar_anonimo();
select is(public.ler_recursos_login(), '{"otp_whatsapp": false}'::jsonb, 'sem configuração vigente → false');
select testes.sair();
-- WhatsApp ligado por nova versão da configuração (F15 fará isso por RPC)
select testes.inserir_config('megasena', 2, tstzrange(now(), null), p_ajuste_flags => '{"otp_whatsapp": true}');
select testes.entrar_anonimo();
select is(public.ler_recursos_login(), '{"otp_whatsapp": true}'::jsonb, 'flag ligada aparece');
select testes.sair();
select * from finish();
rollback;
