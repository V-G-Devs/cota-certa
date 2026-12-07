-- F16.2: conexao_abacatepay com a chave e o segredo do webhook só no Vault (D-11).
begin;
\ir _apoio/F16_cenarios.psql
select plan(19);

-- Fora do beta: recusa.
select testes.entrar_servico();
select throws_ok(format($$select interno.guardar_conexao_abacatepay(%L,'dev','abc_dev_chave_falsa','seg_falso_32_caracteres_no_minimo', true, 'organizador')$$, :'carlos'),
  'P0001', 'recurso_desligado', 'fora do beta não conecta');
select testes.sair();

select testes.f16_beta(true);
select interno.habilitar_beta_abacatepay(:'carlos', true, 'convite beta');

select testes.entrar_servico();
select throws_ok(format($$select interno.guardar_conexao_abacatepay(%L,'dev','abc_dev_chave_falsa','seg_falso_32_caracteres_no_minimo', false, 'organizador')$$, :'carlos'),
  'P0001', 'declaracao_saque_obrigatoria');
select interno.guardar_conexao_abacatepay(:'carlos','dev','abc_dev_chave_falsa','seg_falso_32_caracteres_no_minimo', true, 'organizador') as conexao \gset
select testes.sair();

select is((select status from public.conexao_abacatepay where id = :'conexao'), 'testando', 'nasce testando');
select ok((select row_to_json(c)::text from public.conexao_abacatepay c where id = :'conexao') !~ 'abc_dev_chave_falsa|seg_falso',
  'chave e segredo fora da tabela');
select is((select count(*) from vault.secrets where name like 'abacatepay:' || :'conexao' || ':%')::int, 2, 'dois segredos no Vault');

select testes.entrar_servico();
select is((select chave from interno.ler_segredos_conexao(:'conexao')), 'abc_dev_chave_falsa', 'serviço lê a chave');
select is((select webhook_segredo from interno.ler_segredos_conexao(:'conexao')), 'seg_falso_32_caracteres_no_minimo');
-- Reconectar com conexão testando/ativa no mesmo ambiente: substitui (D-13.27, troca sem pausa).
select throws_ok(format($$select interno.guardar_conexao_abacatepay(%L,'dev','abc_dev_outra','seg_falso_32_caracteres_no_minimo', true, 'orcamento')$$, :'carlos'),
  'P0001', 'conexao_em_andamento', 'uma conexão em andamento por ambiente');
select testes.sair();

-- Cliente: nunca lê segredos nem a tabela; lê o resumo da própria conexão.
select testes.entrar_como(:'carlos');
select throws_ok(format($$select * from interno.ler_segredos_conexao(%L)$$, :'conexao'), '42501');
select throws_ok($$select * from public.conexao_abacatepay$$, '42501', null, 'tabela sem leitura direta');
select is((select status from public.ler_minha_conexao_abacatepay()), 'testando');
select is((select saque_declarado_ausente from public.ler_minha_conexao_abacatepay()), true);
select testes.sair();
select testes.entrar_como(:'bruno');
select is((select count(*) from public.ler_minha_conexao_abacatepay())::int, 0, 'outro perfil não vê a conexão');
select testes.sair();

-- Ativar e desconectar.
select testes.entrar_servico();
select lives_ok(format($$select interno.ativar_conexao_abacatepay(%L, 'webh_1')$$, :'conexao'));
select testes.sair();
select is((select status from public.conexao_abacatepay where id = :'conexao'), 'ativa');
select is((select count(*) from public.evento_auditoria where tipo = 'abacatepay_conectado')::int, 0,
  'conexão não vai para a cadeia pública de nenhum bolão');

-- Cobrança aberta desta conexão mantém os segredos na desconexão.
select testes.reservar(:'b', :'bruno', 1) as reserva \gset
insert into public.pagamento (bolao_id, reserva_id, meio, estado, valor_esperado_ct, conta_ref, cobranca_ref, expira_em)
values (:'b', :'reserva', 'pix_abacatepay', 'aguardando', 2500, :'conexao', 'pix_char_1', now() + interval '30 minutes');
select testes.entrar_servico();
select is(interno.desconectar_conexao_abacatepay(:'conexao', 'organizador pediu'), 1, 'devolve as cobranças abertas');
select testes.sair();
select is((select status from public.conexao_abacatepay where id = :'conexao'), 'desconectada');
select is((select count(*) from vault.secrets where name like 'abacatepay:' || :'conexao' || ':%')::int, 2,
  'segredos ficam enquanto há cobrança aberta');

select * from finish();
rollback;
