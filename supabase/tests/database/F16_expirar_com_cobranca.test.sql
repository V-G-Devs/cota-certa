-- PGX-401: reserva com cobrança do AbacatePay em andamento não expira antes da janela de 30 min
-- depois do vencimento da cobrança (a mesma da reconciliação). Pix pago no prazo com webhook atrasado
-- confirma em vez de virar devolução.
begin;
\ir _apoio/F16_cenarios.psql
select plan(7);

select testes.f16_automatico(:'b') as conexao \gset
select testes.criar_usuario('+5569999991611', 'Ana Participante') as ana \gset
select testes.aceitar_documentos(:'ana');

-- Bruno: cobrança automática aguardando, reserva e cobrança vencidas há 1 minuto.
select testes.f16_pagamento_auto(:'b', :'bruno', 2, 'pix_exp_1') as pg1 \gset
select reserva_id as r1 from public.pagamento where id = :'pg1' \gset
update public.reserva set expira_em = now() - interval '1 minute' where id = :'r1';
update public.pagamento set expira_em = now() - interval '1 minute' where id = :'pg1';

-- Ana: reserva sem cobrança, vencida há 1 minuto (expira como antes).
select testes.reservar(:'b', :'ana', 1) as r2 \gset
update public.reserva set expira_em = now() - interval '1 minute' where id = :'r2';

select is(interno.expirar_reservas(500, now()), 1, 'só a reserva sem cobrança expira');
select is((select estado from public.reserva where id = :'r2'), 'expirada', 'sem cobrança expira como antes');
select is((select estado from public.reserva where id = :'r1'), 'ativa', 'com cobrança aguardando espera a janela');
select is((select estado from public.pagamento where id = :'pg1'), 'aguardando', 'pagamento continua aguardando');

-- Webhook atrasado de um Pix pago no prazo: confirma, sem devolução.
select is(interno.aplicar_pagamento_verificado('pix_exp_1', 5000, 80, now() - interval '2 minutes', null),
  'confirmado', 'Pix no prazo com webhook atrasado confirma');

-- Passada a janela, a cobrança sem pagamento expira.
select testes.f16_pagamento_auto(:'b', :'ana', 1, 'pix_exp_2') as pg3 \gset
select reserva_id as r3 from public.pagamento where id = :'pg3' \gset
update public.reserva set expira_em = now() - interval '1 minute' where id = :'r3';
update public.pagamento set expira_em = now() - interval '1 minute' where id = :'pg3';
select is(interno.expirar_reservas(500, now() + interval '31 minutes'), 1, 'depois da janela expira');
select is((select estado from public.pagamento where id = :'pg3'), 'expirado', 'pagamento expira junto');

select * from finish();
rollback;
