-- F06.7: alterar_recebedor_pix até o fechamento (D-13.24, D-13.27, RF3) e confirmar_aviso_pix.
begin;
\ir _apoio/F06_cenarios.psql
select plan(10);

select testes.bolao_aberto(10, 2500, 'FIRMA26') as bolao \gset
select testes.organizador(:'bolao') as organizador \gset
select testes.criar_usuario('+5511987650001', 'Ana Silva') as perfil_a \gset
select testes.criar_usuario('+5511987650002', 'Bruno Souza') as perfil_b \gset
select testes.criar_usuario('+5511987650003', 'Carla Dias') as perfil_c \gset

select testes.reservar(:'bolao', :'perfil_a', 2) as reserva_a \gset
select testes.reservar(:'bolao', :'perfil_b', 2) as reserva_b \gset
select testes.reservar(:'bolao', :'perfil_c', 1) as reserva_c \gset

-- A prepara Pix na chave antiga
select testes.entrar_servico();
select interno.preparar_pagamento(:'reserva_a', :'perfil_a', 'old-k1');
select testes.sair();

-- Organizador troca chave para e-mail
select testes.entrar_como(:'organizador');
select public.alterar_recebedor_pix(:'bolao', 'email', 'carlos@email.com', 'Carlos A. Silva', 'troquei de banco', 'chave-0001') as troca \gset
select is(:'troca'::jsonb ->> 'mascara', 'c***@email.com', 'máscara do e-mail (F04)');
select (:'troca'::jsonb ->> 'versao_id')::uuid as versao_nova \gset
select testes.sair();

select is((select count(*) from public.chave_pix_historico where bolao_id = :'bolao' and vigente_ate is null)::int, 1, 'uma versão vigente');
select is((select count(*) from public.notificacao where tipo = 'chave_pix_alterada' and bolao_id = :'bolao')::int, 3, 'três participantes avisados');
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'chave_pix_alterada')::int, 1, 'no histórico');

-- RF3: QR seguinte já sai com chave nova e aviso pendente; tentativa antiga preservada
select testes.entrar_servico();
select interno.preparar_pagamento(:'reserva_a', :'perfil_a', 'new-k2') as novo_pix \gset
select is(:'novo_pix'::jsonb ->> 'mascara_chave', 'c***@email.com', 'RF3: QR seguinte sai com chave nova');
select ok(:'novo_pix'::jsonb -> 'aviso_chave_pendente' is not null and :'novo_pix'::jsonb -> 'aviso_chave_pendente' <> 'null'::jsonb, 'RF3: aviso pendente antes da ciência');
select testes.sair();

-- Chave inválida recusada
select testes.entrar_como(:'organizador');
select throws_ok(format('select public.alterar_recebedor_pix(%L,%L,%L,%L,%L,%L)', :'bolao', 'celular', '123', 'Carlos', 'x', 'chave-0002'), 'P0001', 'chave_pix_invalida', 'chave inválida recusada');
select testes.sair();

-- Depois do fechamento, troca é bloqueada (D-13.24)
select testes.fechar(:'bolao', conciliacao_ate => now() + interval '2 hours');
select testes.entrar_como(:'organizador');
select throws_ok(format('select public.alterar_recebedor_pix(%L,%L,%L,%L,%L,%L)', :'bolao', 'email', 'x@y.com', 'Carlos', 'x', 'chave-0003'), 'P0001', 'chave_pix_bloqueada_apos_fechamento', 'bloqueada após fechamento');
select testes.sair();

-- Ciência idempotente limpa aviso_chave_pendente
select testes.entrar_como(:'perfil_a');
select lives_ok(
  format('select public.confirmar_aviso_pix(%L,%L); select public.confirmar_aviso_pix(%L,%L)', :'bolao', :'versao_nova', :'bolao', :'versao_nova'),
  'ciência idempotente'
);
select testes.sair();
select testes.entrar_servico();
select is((interno.preparar_pagamento(:'reserva_a', :'perfil_a', 'new-k2')) -> 'aviso_chave_pendente', 'null'::jsonb, 'aviso some após ciência');
select testes.sair();

select * from finish();
rollback;
