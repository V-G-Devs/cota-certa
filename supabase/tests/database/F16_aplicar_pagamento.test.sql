-- F16.8: aplicar_pagamento_verificado com a janela da D-01, divergência e pago fora do prazo (L-06, L-75).
begin;
\ir _apoio/F16_cenarios.psql
select plan(22);

select testes.f16_automatico(:'b') as conexao \gset
select testes.criar_usuario('+5569999991605', 'Ana Participante') as ana \gset
select testes.criar_usuario('+5569999991606', 'Duda Participante') as duda \gset
select testes.criar_usuario('+5569999991607', 'Edu Participante') as edu \gset
select testes.aceitar_documentos(:'ana');
select testes.aceitar_documentos(:'duda');
select testes.aceitar_documentos(:'edu');

-- Aberto: confirma, idempotente.
select testes.f16_pagamento_auto(:'b', :'bruno', 2, 'pix_char_1') as pg1 \gset
select reserva_id as r1 from public.pagamento where id = :'pg1' \gset
select is(interno.aplicar_pagamento_verificado('pix_char_1', 5000, 80, now(), null), 'confirmado');
select is((select count(*) from public.cota where reserva_id = :'r1' and estado = 'paga')::int, 2, 'cotas pagas');
select is((select meio || '/' || valor_recebido_ct || '/' || taxa_ct from public.pagamento where id = :'pg1'),
  'pix_abacatepay/5000/80', 'taxa guardada à parte, nunca somada à cota (L-05)');
select is((select count(*) from public.pagamento_cota where pagamento_id = :'pg1' and ativo)::int, 2);
select is(interno.aplicar_pagamento_verificado('pix_char_1', 5000, 80, now(), null), 'ja_confirmado');
select is((select count(*) from public.evento_auditoria where bolao_id = :'b' and tipo = 'pagamento_confirmado')::int, 1,
  'sem evento duplicado');
select is((select dados_publicaveis ->> 'origem' from public.evento_auditoria
            where bolao_id = :'b' and tipo = 'pagamento_confirmado'), 'automatica');
select is((select count(*) from public.notificacao where tipo = 'cota_confirmada' and destinatario_id = :'bruno')::int, 1,
  'um aviso ao titular');
select is((select count(*) from public.evento_auditoria where bolao_id = :'b' and tipo = 'regras_travadas')::int, 1,
  'primeira confirmação trava os combinados');

-- Divergente: valor diferente não aloca.
select testes.f16_pagamento_auto(:'b', :'ana', 1, 'pix_char_2') as pg2 \gset
select is(interno.aplicar_pagamento_verificado('pix_char_2', 2000, 80, now(), null), 'divergente');
select is((select estado from public.pagamento where id = :'pg2'), 'divergente');
select is((select count(*) from public.pagamento_cota where pagamento_id = :'pg2')::int, 0, 'nada alocado');
select is((select count(*) from public.notificacao where tipo = 'pix_automatico_divergente')::int, 1, 'aviso ao organizador');
select is(interno.aplicar_pagamento_verificado('pix_char_2', 2000, 80, now(), null), 'divergente', 'repetido não duplica');
select is((select count(*) from public.notificacao where tipo = 'pix_automatico_divergente')::int, 1);

-- Fechado: dentro das 2 h confirma pelo instante recebido (L-75), mesmo processado depois.
select testes.f16_pagamento_auto(:'b', :'duda', 1, 'pix_char_3') as pg3 \gset
select testes.f16_pagamento_auto(:'b', :'edu', 1, 'pix_char_4') as pg4 \gset
select testes.fechar(:'b', now() + interval '2 hours');
select conciliacao_ate as ate from public.bolao where id = :'b' \gset
select is(interno.aplicar_pagamento_verificado('pix_char_3', 2500, 80, :'ate'::timestamptz - interval '1 minute', null), 'confirmado');

-- Recebido depois de conciliacao_ate: confirmado sem alocação, devolução pendente e ocorrência financeira.
select is(interno.aplicar_pagamento_verificado('pix_char_4', 2500, 80, :'ate'::timestamptz + interval '1 minute', null), 'fora_do_prazo');
select is((select count(*) from public.pagamento_cota where pagamento_id = :'pg4')::int, 0, 'sem alocação');
select is((select tipo || '/' || estado || '/' || valor_ct from public.ajuste_cota where pagamento_id = :'pg4'),
  'fora_do_jogo/pendente/2500', 'devolução pendente');
select is((select count(*) from public.ocorrencia where tipo = 'financeira' and bolao_id = :'b')::int, 1);
select is((select count(*) from public.notificacao where tipo = 'pix_fora_do_prazo')::int, 1);

select is(interno.aplicar_pagamento_verificado('nao_existe', 2500, 0, now(), null), 'cobranca_desconhecida');

select * from finish();
rollback;
