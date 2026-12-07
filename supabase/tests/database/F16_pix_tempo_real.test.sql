-- F16.11: D02 acompanha o pagamento automático (estado + Broadcast) e D04 lê recebido menos taxas.
begin;
\ir _apoio/F16_cenarios.psql
select plan(17);

select testes.f16_automatico(:'b') as conexao \gset
select testes.criar_usuario('+5569999991608', 'Estranho F16') as estranho \gset
select testes.f16_pagamento_auto(:'b', :'bruno', 2, 'pix_tr_1') as pg1 \gset
select reserva_id as r1 from public.pagamento where id = :'pg1' \gset

-- Estado do pagamento da reserva: titular lê; quem não é do bolão, não.
select testes.entrar_como(:'bruno');
select is(public.estado_pagamento_reserva(:'r1') ->> 'estado', 'aguardando', 'titular vê aguardando');
select is(public.estado_pagamento_reserva(:'r1') ->> 'confirmado_em', null, 'sem confirmação ainda');
select testes.entrar_como(:'estranho');
select throws_ok(format($$select public.estado_pagamento_reserva(%L)$$, :'r1'), 'P0001', 'reserva_inexistente');
select testes.sair();

-- Confirmação automática manda Broadcast pagamento_atualizado no canal privado do bolão.
select interno.aplicar_pagamento_verificado('pix_tr_1', 5000, 80, now(), null);
select is((select count(*) from realtime.messages
            where topic = 'bolao:' || :'b' and event = 'pagamento_atualizado'
              and payload ->> 'pagamento_id' = :'pg1' and payload ->> 'estado' = 'confirmado')::int, 1,
  'Broadcast com pagamento_id e estado');
select is((select count(*) from realtime.messages
            where topic = 'bolao:' || :'b' and event = 'pagamento_atualizado'
              and payload::text ~ '(nome|telefone|valor)')::int, 0, 'Broadcast sem dado pessoal nem valor');
select testes.entrar_como(:'bruno');
select is(public.estado_pagamento_reserva(:'r1') ->> 'estado', 'confirmado');
select isnt(public.estado_pagamento_reserva(:'r1') ->> 'confirmado_em', null, 'hora da confirmação');
select testes.sair();

-- Pagamento do modo simples (sem cobrança externa: meio pix_chave) não dispara o Broadcast.
select testes.reservar(:'b', :'bruno', 1) as r_simples \gset
select (interno.preparar_pagamento(:'r_simples', :'bruno', 'f16-simples') ->> 'pagamento_id') as pg_simples \gset
select count(*) as antes from realtime.messages where event = 'pagamento_atualizado' \gset
update public.pagamento set estado = 'informado' where id = :'pg_simples' and meio = 'pix_chave';
select is((select estado || '/' || meio from public.pagamento where id = :'pg_simples'), 'informado/pix_chave',
  'o pagamento simples mudou de estado');
select is((select count(*) from realtime.messages where event = 'pagamento_atualizado')::int, :antes::int, 'simples não emite');

-- D04: recebido pelo AbacatePay menos taxas, só para a organização.
select testes.f16_pagamento_auto(:'b', :'bruno', 1, 'pix_tr_2') as pg2 \gset
select interno.aplicar_pagamento_verificado('pix_tr_2', 2500, 80, now(), null);
select testes.entrar_como(:'carlos');
select is((public.resumo_abacatepay_bolao(:'b') ->> 'recebido_ct')::bigint, 7500::bigint, 'soma dos confirmados');
select is((public.resumo_abacatepay_bolao(:'b') ->> 'taxas_ct')::bigint, 160::bigint, 'soma das taxas');
select is(public.resumo_abacatepay_bolao(:'b') ->> 'modo_pix', 'automatico');
-- Os dois foram confirmados sem webhook (reconciliação) e agora mesmo: ainda não é alerta.
select is(public.resumo_abacatepay_bolao(:'b') ->> 'webhook_sem_resposta_min', null, 'menos de 15 min não alerta');
select testes.sair();
update public.pagamento set pago_em = now() - interval '40 minutes', confirmado_em = now() - interval '40 minutes'
 where id in (:'pg1', :'pg2');
select testes.entrar_como(:'carlos');
select ok((public.resumo_abacatepay_bolao(:'b') ->> 'webhook_sem_resposta_min')::int >= 40,
  'confirmados só pela reconciliação há 40 min: webhook sem resposta');
select testes.sair();
-- Um webhook processado depois disso apaga o alerta.
insert into public.entrada_webhook (provedor, ambiente, conta_ref, evento_ref, digest, tipo, cobranca_ref, estado, processada_em)
values ('abacatepay', 'dev', :'conexao', 'ev_tr_3', decode(repeat('ab', 32), 'hex'), 'transparent.completed', 'pix_tr_2',
        'processada', now());
select testes.entrar_como(:'carlos');
select is(public.resumo_abacatepay_bolao(:'b') ->> 'webhook_sem_resposta_min', null, 'webhook chegou: sem alerta');
select testes.entrar_como(:'bruno');
select throws_ok(format($$select public.resumo_abacatepay_bolao(%L)$$, :'b'), 'P0001', 'sem_permissao');
select testes.sair();

-- Flag desligada: a RPC do automático responde recurso_desligado.
select testes.f16_beta(false);
select testes.entrar_como(:'carlos');
select throws_ok(format($$select public.resumo_abacatepay_bolao(%L)$$, :'b'), 'P0001', 'recurso_desligado');
select testes.sair();

select * from finish();
rollback;
