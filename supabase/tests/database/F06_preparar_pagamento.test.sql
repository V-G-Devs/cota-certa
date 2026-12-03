-- F06.2: interno.preparar_pagamento (txid, reutilização, troca de chave, aviso pendente e pós-fechamento).
begin;
\ir _apoio/F06_cenarios.psql
select plan(10);

select testes.bolao_aberto(10, 2500, 'FIRMA26') as bolao \gset
select testes.criar_usuario('+5511987650001', 'Ana Silva') as perfil_a \gset
select testes.criar_usuario('+5511987650002', 'Bruno Souza') as perfil_b \gset
-- B pega cotas 1..6; A pega cotas 7 e 8
select testes.reservar(:'bolao', :'perfil_b', 6) as reserva_b \gset
select testes.reservar(:'bolao', :'perfil_a', 2) as reserva \gset

select testes.entrar_servico();
select is((interno.preparar_pagamento(:'reserva', :'perfil_a', 'k1')) ->> 'txid', 'FIRMA26C07', 'txid pelo convite e menor cota');
select is((interno.preparar_pagamento(:'reserva', :'perfil_a', 'k1')) ->> 'valor_ct', '5000', 'um Pix cobre a reserva inteira');
select is((interno.preparar_pagamento(:'reserva', :'perfil_a', 'k1')) ->> 'reutilizado', 'true', 'segunda chamada reutiliza');
select testes.sair();

select is((select count(*) from public.pagamento where reserva_id = :'reserva')::int, 1, 'repetição não cria tentativa');
select is((select estado from public.cota where numero = 7 and bolao_id = :'bolao'), 'aguardando_pagamento', 'cota aguardando');

select testes.entrar_servico();
select throws_ok(format('select interno.preparar_pagamento(%L, %L, %L)', :'reserva', :'perfil_b', 'k2'), 'P0001', 'sem_permissao', 'outro usuário não prepara');
select testes.sair();

-- troca de chave e nova chamada: nova tentativa com sufixo, antiga preservada, aviso pendente preenchido
select testes.trocar_chave(:'bolao', 'email', 'carlos@email.com');
select testes.entrar_servico();
select interno.preparar_pagamento(:'reserva', :'perfil_a', 'k3') as res_nova \gset
select is(:'res_nova'::jsonb ->> 'txid', 'FIRMA26C07R2', 'nova tentativa com sufixo');
select is(:'res_nova'::jsonb #>> '{aviso_chave_pendente,mascara_nova}', 'c***@email.com', 'aviso de chave pendente');
select testes.sair();

select is((select count(*) from public.pagamento where reserva_id = :'reserva' and estado = 'aguardando')::int, 2, 'antiga continua conciliável');

-- depois do fechamento, reserva sem tentativa falha com bolao_fechado
select testes.fechar(:'bolao');
select testes.entrar_servico();
select throws_ok(format('select interno.preparar_pagamento(%L, %L, %L)', :'reserva_b', :'perfil_b', 'k4'), 'P0001', 'bolao_fechado', 'sem tentativa após fechamento falha');
select testes.sair();

select * from finish();
rollback;
