-- F06.6: interno.expirar_reservas por pg_cron e liberação de cotas (L-08, reconciliação item 22).
begin;
\ir _apoio/F06_cenarios.psql
select plan(9);

select testes.bolao_aberto(10, 2500, 'FIRMA26') as bolao \gset
select testes.criar_usuario('+5511987650001', 'Ana Silva') as perfil_a \gset
select testes.criar_usuario('+5511987650002', 'Bruno Souza') as perfil_b \gset
select testes.criar_usuario('+5511987650003', 'Carla Dias') as perfil_c \gset

select testes.reservar(:'bolao', :'perfil_a', 2) as reserva_vencida \gset
select testes.reservar(:'bolao', :'perfil_b', 2) as reserva_informada \gset
select testes.reservar(:'bolao', :'perfil_c', 2) as reserva_no_fechamento \gset

-- A tem tentativa aguardando e está vencida
select testes.entrar_servico();
select interno.preparar_pagamento(:'reserva_vencida', :'perfil_a', 'exp-k1');
select testes.sair();
update public.reserva set expira_em = now() - interval '1 minute' where id = :'reserva_vencida';

-- B avisou "Já paguei" e expira_em já passou: NÃO deve vencer antes do fechamento
select testes.entrar_como(:'perfil_b');
select public.informar_pagamento(:'reserva_informada');
select testes.sair();
update public.reserva set expira_em = now() - interval '1 minute' where id = :'reserva_informada';

-- C vence exatamente no fecha_em do bolão: fica protegida até conciliacao_ate (F08)
update public.bolao set fecha_em = now() - interval '1 second' where id = :'bolao';
update public.reserva set expira_em = (select fecha_em from public.bolao where id = :'bolao') where id = :'reserva_no_fechamento';

select count(*)::int as livres_antes from public.cota where bolao_id = :'bolao' and estado = 'livre' \gset

select is(interno.expirar_reservas(500, now()), 1, 'só a reserva vencida e sem aviso de pagamento');
select is((select estado from public.reserva where id = :'reserva_vencida')::text, 'expirada', 'reserva expirada');
select is((select count(*) from public.cota where bolao_id = :'bolao' and estado = 'livre')::int, :'livres_antes'::int + 2, 'duas cotas voltam');
select is((select count(*) from public.verificacao_cota where reserva_id = :'reserva_vencida' and revogado_em is null)::int, 0, 'tokens revogados');
select is((select estado from public.pagamento where reserva_id = :'reserva_vencida' limit 1)::text, 'expirado', 'tentativa aguardando expira');
select is((select estado from public.reserva where id = :'reserva_informada')::text, 'ativa', 'reserva com Já paguei não vence');
select is((select estado from public.reserva where id = :'reserva_no_fechamento')::text, 'ativa', 'reserva que vence no fechamento fica protegida');
select is(interno.expirar_reservas(500, now()), 0, 'idempotente');
select ok(exists(select 1 from cron.job where jobname = 'expirar-reservas'), 'job expirar-reservas agendado no pg_cron');

select * from finish();
rollback;
