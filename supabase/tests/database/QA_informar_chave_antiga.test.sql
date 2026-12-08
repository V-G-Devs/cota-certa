-- PGX-463: depois da troca de chave, "Já paguei" na tentativa nova não pode devolver sucesso sem gravar.
-- Se o pagamento já foi informado na chave antiga, o servidor recusa com ja_informado_chave_antiga.
begin;
\ir _apoio/F06_cenarios.psql
select plan(5);

select testes.bolao_aberto(10, 2500, 'FIRMA77') as bolao \gset
select testes.criar_usuario('+5511987650071', 'Ana Silva') as perfil_a \gset
select testes.reservar(:'bolao', :'perfil_a', 1) as reserva \gset

select testes.entrar_como(:'perfil_a');
select is((public.informar_pagamento(:'reserva')) ->> 'estado', 'informado', 'informa na chave antiga');
select is((public.informar_pagamento(:'reserva')) ->> 'estado', 'informado', 'repetir na mesma chave continua idempotente');
select testes.sair();

select testes.trocar_chave(:'bolao', 'email', 'carlos@exemplo.test') as chave_nova \gset
insert into public.pagamento (bolao_id, reserva_id, recebedor_versao_id, meio, estado, valor_esperado_ct, txid, expira_em)
values (:'bolao', :'reserva', :'chave_nova', 'pix_chave', 'aguardando', 2500, 'FIRMA77C01R2', now() + interval '1 day')
returning id as pagamento_novo \gset

select testes.entrar_como(:'perfil_a');
select throws_ok(format('select public.informar_pagamento(%L)', :'reserva'), 'P0001', 'ja_informado_chave_antiga',
  'na chave nova, recusa em vez de devolver sucesso sem gravar');
select testes.sair();

select is((select estado from public.pagamento where id = :'pagamento_novo'), 'aguardando', 'a tentativa nova não muda');
select is((select count(*) from public.pagamento where reserva_id = :'reserva' and estado = 'informado')::int, 1,
  'continua um único pagamento informado');

select * from finish();
rollback;
