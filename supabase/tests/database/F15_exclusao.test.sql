begin;
\ir _apoio/F08_cenarios.psql
\ir _apoio/F12_cenarios.psql
select plan(8);
select testes.bolao_rateavel(3) as b_pago \gset
select testes.perfil('bia') as titular \gset
select organizador_id as org from public.bolao where id = :'b_pago' \gset
select id as part_pago from public.participante where bolao_id = :'b_pago' and perfil_id = :'titular' \gset
select testes.rateio_final(:'b_pago', 100) as rateio \gset
select testes.entrar_como(:'org');
select public.confirmar_rateio(:'b_pago', :'rateio', 'f15-confirma-rateio');
select testes.sair();

select pg_temp.bolao_fechavel(1, 0, 0, 600) as b_livre \gset
select r.id as reserva_livre, r.participante_id as part_livre
  from public.reserva r where r.bolao_id = :'b_livre' \gset
update public.participante set perfil_id = :'titular' where id = :'part_livre';
select testes.dar_papel(:'b_livre', :'titular', 'participante');
insert into public.participante_privado (participante_id, nome_completo)
values (:'part_livre', 'Titular fictício'), (:'part_pago', 'Titular fictício')
on conflict (participante_id) do update set nome_completo = excluded.nome_completo;
create temp table cadeia_antes as select * from public.evento_auditoria where bolao_id = :'b_pago';

select testes.entrar_como(:'titular');
select public.solicitar_exclusao('EXCLUIR', 'f15-pede-exclusao') as pedido \gset
select matches(:'pedido'::jsonb->>'protocolo', '^PRV-', 'pendência não impede protocolo');
select testes.sair();
select id as pedido_id from public.pedido_privacidade where protocolo = :'pedido'::jsonb->>'protocolo' \gset
select is(interno.executar_exclusao(:'pedido_id'), 'agendado', 'repasse pendente agenda a parte retida');
select is((select estado from public.reserva where id = :'reserva_livre'), 'expirada', 'reserva sem pagamento expira');
select ok(not exists (select 1 from public.participante_privado where participante_id = :'part_livre'), 'apaga dados fora da obrigação');
select ok(exists (select 1 from public.participante_privado where participante_id = :'part_pago'), 'preserva dados necessários ao repasse');
select ok((select liberacao_prevista is not null from public.pedido_privacidade where id = :'pedido_id'), 'pedido mostra a data prevista');
select is(interno.primeira_quebra_cadeia(:'b_pago'), null::bigint, 'cadeia continua verificável');
select ok((select count(*) from cadeia_antes) > 0 and not exists (
  select * from cadeia_antes except select * from public.evento_auditoria where bolao_id = :'b_pago'
), 'eventos existentes preservados byte a byte');
select * from finish();
rollback;
