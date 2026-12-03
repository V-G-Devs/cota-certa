-- F06.3: informar_pagamento ("Já paguei") com idempotência, evento, aviso ao organizador e janela de 2h.
begin;
\ir _apoio/F06_cenarios.psql
select plan(8);

select testes.bolao_aberto(10, 2500, 'FIRMA26') as bolao \gset
select testes.organizador(:'bolao') as organizador \gset
select testes.criar_usuario('+5511987650001', 'Ana Silva') as perfil_a \gset
select testes.criar_usuario('+5511987650002', 'Bruno Souza') as perfil_b \gset
select testes.criar_usuario('+5511987650003', 'Carla Dias') as perfil_c \gset

select testes.reservar(:'bolao', :'perfil_a', 2) as reserva \gset
select testes.reservar(:'bolao', :'perfil_c', 1) as reserva_c \gset

select testes.entrar_como(:'perfil_a');
select is((public.informar_pagamento(:'reserva')) ->> 'estado', 'informado', 'titular informa');
select is((public.informar_pagamento(:'reserva')) ->> 'estado', 'informado', 'repetir é idempotente');
select testes.sair();

select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'pagamento_informado')::int, 1, 'um evento');
select is((select count(*) from public.notificacao where destinatario_id = :'organizador' and tipo = 'pagamento_informado')::int, 1, 'um aviso ao organizador');

select testes.entrar_como(:'perfil_b');
select throws_ok(format('select public.informar_pagamento(%L)', :'reserva'), 'P0001', 'sem_permissao', 'outro usuário não informa');
select testes.sair();

-- bolão fechado com prazo ainda aberto permite informar (Pix feito em cima da hora, D-01)
select testes.fechar(:'bolao', conciliacao_ate => now() + interval '1 hour');
select testes.entrar_como(:'perfil_c');
select is((public.informar_pagamento(:'reserva_c')) ->> 'estado', 'informado', 'informa dentro das 2h após fechamento');
select testes.sair();

-- bolão fechado com prazo de 2h já vencido recusa
select testes.reservar(:'bolao', :'perfil_b', 1) as reserva_b \gset
select testes.definir_conciliacao_ate(:'bolao', now() - interval '1 minute');
select testes.entrar_como(:'perfil_b');
select throws_ok(format('select public.informar_pagamento(%L)', :'reserva_b'), 'P0001', 'prazo_conciliacao_encerrado', 'após conciliacao_ate recusa');
select testes.sair();

select is((select estado from public.reserva where id = :'reserva')::text, 'ativa', 'informar não altera a reserva');

select * from finish();
rollback;
