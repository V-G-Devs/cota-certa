-- PGX-402: confirmação automática segura contra a conciliação manual, a expiração e o corte
-- (revisão S1, S2, S5, S7).
begin;
\ir _apoio/F16_cenarios.psql
select plan(16);

select testes.f16_automatico(:'b') as conexao \gset
select testes.criar_usuario('+5569999991621', 'Ana S1') as ana \gset
select testes.criar_usuario('+5569999991622', 'Duda S5') as duda \gset
select testes.criar_usuario('+5569999991623', 'Edu S7') as edu \gset
select testes.aceitar_documentos(:'ana');
select testes.aceitar_documentos(:'duda');
select testes.aceitar_documentos(:'edu');

-- S1 + S2: organizador confirma em dinheiro; a cobrança automática não é reclassificada e, se o
-- Pix dela também cair, vira segundo recebimento com devolução, sem abortar nem realocar cotas.
select testes.f16_pagamento_auto(:'b', :'ana', 1, 'pix_s1') as pg_s1 \gset
select reserva_id as r_s1 from public.pagamento where id = :'pg_s1' \gset
select testes.entrar_como(:'carlos');
select is(public.conciliar_pagamentos_manuais(:'b', jsonb_build_array(
  jsonb_build_object('reserva_id', :'r_s1', 'decisao', 'confirmar', 'meio', 'dinheiro')), 'f16-s1-din') #>> '{itens,0,ok}',
  'true', 'S1: confirmação em dinheiro');
select testes.sair();
select is((select meio || '/' || cobranca_ref from public.pagamento where id = :'pg_s1'), 'pix_abacatepay/pix_s1',
  'S1: a tentativa automática não é reclassificada');
select is((select count(*) from public.pagamento where reserva_id = :'r_s1' and meio = 'dinheiro' and estado = 'confirmado')::int,
  1, 'S1: dinheiro em tentativa própria');
select is(interno.aplicar_pagamento_verificado('pix_s1', 2500, 80, now(), null), 'duplicado',
  'S2: o Pix da cobrança também caiu');
select is((select count(*) from public.pagamento_cota pc join public.pagamento p on p.id = pc.pagamento_id
            where p.reserva_id = :'r_s1' and pc.ativo)::int, 1, 'S2: a cota segue alocada uma vez só');
select is((select tipo || '/' || estado || '/' || valor_ct from public.ajuste_cota where chave_fato = 'duplicado:' || :'pg_s1'),
  'fora_do_jogo/pendente/2500', 'S2: devolução do segundo recebimento');
select is(interno.aplicar_pagamento_verificado('pix_s1', 2500, 80, now(), null), 'duplicado', 'S2: idempotente');
select is((select count(*) from public.ajuste_cota where pagamento_id = :'pg_s1')::int, 1);

-- S1: sem meio explícito, confirma a própria tentativa automática e mantém o meio; o webhook depois
-- só completa a taxa.
select testes.f16_pagamento_auto(:'b', :'ana', 1, 'pix_s1b') as pg_s1b \gset
update public.pagamento set taxa_ct = null where id = :'pg_s1b';
select reserva_id as r_s1b from public.pagamento where id = :'pg_s1b' \gset
select testes.entrar_como(:'carlos');
select public.conciliar_pagamentos_manuais(:'b', jsonb_build_array(
  jsonb_build_object('reserva_id', :'r_s1b', 'decisao', 'confirmar')), 'f16-s1-pix');
select testes.sair();
select is((select meio || '/' || estado from public.pagamento where id = :'pg_s1b'), 'pix_abacatepay/confirmado');
select is(interno.aplicar_pagamento_verificado('pix_s1b', 2500, 80, now(), null), 'ja_confirmado');
select is((select taxa_ct from public.pagamento where id = :'pg_s1b'), 80::bigint, 'S1: taxa completada pelo provedor');

-- S7: reserva expira antes da reconciliação; a cobrança paga continua elegível e vira devolução.
select testes.f16_pagamento_auto(:'b', :'edu', 1, 'pix_s7') as pg_s7 \gset
select interno.expirar_reservas(500, now() + interval '3 days');
select is((select estado from public.pagamento where id = :'pg_s7'), 'expirado');
select is((select count(*) from interno.cobrancas_para_reconciliar(100) where pagamento_id = :'pg_s7')::int, 1,
  'S7: expirada segue na reconciliação dentro da janela');
select is(interno.aplicar_pagamento_verificado('pix_s7', 2500, 80, now(), null), 'fora_do_prazo',
  'S7: Pix pago depois da expiração vira devolução');

-- S5: "Achei o Pix" depois do corte e webhook atrasado do mesmo Pix geram uma devolução só.
select testes.f16_pagamento_auto(:'b', :'duda', 1, 'pix_s5') as pg_s5 \gset
select reserva_id as r_s5 from public.pagamento where id = :'pg_s5' \gset
update public.pagamento set estado = 'verificacao_pendente', informado_em = now() where id = :'pg_s5';
select testes.fechar(:'b', conciliacao_ate => now() - interval '1 minute');
select testes.entrar_como(:'carlos');
select public.conciliar_pagamentos_manuais(:'b', jsonb_build_array(
  jsonb_build_object('reserva_id', :'r_s5', 'decisao', 'achei_pix')), 'f16-s5-achei');
select testes.sair();
select is(interno.aplicar_pagamento_verificado('pix_s5', 2500, 80, now(), null), 'fora_do_prazo');
select is((select count(*) from public.ajuste_cota where pagamento_id = :'pg_s5')::int, 1, 'S5: uma devolução só');

select * from finish();
rollback;
