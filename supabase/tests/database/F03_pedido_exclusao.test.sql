-- F03.6: pedido de exclusão com impedimentos, protocolo e consulta (unitário).
-- Ruling: consultar_pedido_privacidade devolve {"erro": ...} em vez de lançar, para o contador de
-- recibos errados ser gravado (uma exceção desfaz a transação inteira da RPC).
begin;
select plan(16);
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
select testes.criar_bolao(:'carlos', 'aberto') as b \gset
select testes.entrar_como(:'carlos');
select is(jsonb_array_length(public.consultar_impedimentos_exclusao()->'impedimentos'), 1);
select is((public.consultar_impedimentos_exclusao()->'impedimentos'->0->>'liberacao_prevista')::timestamptz, '2027-03-31 20:00-03'::timestamptz, 'sorteio 31/12 20:00 + 90 dias');
select throws_ok($$ select public.solicitar_exclusao('excluir', 'chave-exclusao-1') $$, 'P0001', 'confirmacao_invalida');
select public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-1') as p \gset
select ok((:'p'::jsonb)->>'protocolo' ~ '^PRV-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$');
select ok((:'p'::jsonb)->>'recibo' is not null);
select is(public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-2')->>'protocolo', (:'p'::jsonb)->>'protocolo', 'pedido ativo reaproveita o protocolo');
select is(public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-2')->>'recibo', null);
select testes.entrar_anonimo();
select is(public.consultar_pedido_privacidade((:'p'::jsonb)->>'protocolo', (:'p'::jsonb)->>'recibo')->>'estado', 'solicitado');
select is(public.consultar_pedido_privacidade((:'p'::jsonb)->>'protocolo', 'errado')->>'erro', 'pedido_nao_encontrado');
-- recibo perdido (resposta caiu ou outra aba): um novo recibo troca o antigo
select testes.entrar_como(:'carlos');
select public.reemitir_recibo_exclusao() as r \gset
select is((:'r'::jsonb)->>'protocolo', (:'p'::jsonb)->>'protocolo', 'mesmo protocolo');
select ok((:'r'::jsonb)->>'recibo' is not null and (:'r'::jsonb)->>'recibo' <> (:'p'::jsonb)->>'recibo', 'recibo novo');
select testes.entrar_anonimo();
select is(public.consultar_pedido_privacidade((:'p'::jsonb)->>'protocolo', (:'p'::jsonb)->>'recibo')->>'erro', 'pedido_nao_encontrado', 'recibo antigo deixa de valer');
select is(public.consultar_pedido_privacidade((:'p'::jsonb)->>'protocolo', (:'r'::jsonb)->>'recibo')->>'estado', 'solicitado', 'recibo novo vale');
select testes.sair();
select testes.criar_usuario('+5569999990003', 'Ana P.') as ana \gset
select testes.entrar_como(:'ana');
select throws_ok($$ select public.reemitir_recibo_exclusao() $$, 'P0001', 'pedido_nao_encontrado');
select testes.entrar_como(:'carlos', interval '20 minutes');
select throws_ok($$ select public.solicitar_exclusao('EXCLUIR', 'chave-exclusao-3') $$, 'P0001', 'reautenticacao_necessaria');
select throws_ok($$ select public.reemitir_recibo_exclusao() $$, 'P0001', 'reautenticacao_necessaria');
select testes.sair();
select * from finish();
rollback;
