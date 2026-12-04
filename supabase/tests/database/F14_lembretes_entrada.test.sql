begin;
\ir _apoio/F14_cenarios.psql
select plan(9);
\set agora '2026-12-30 17:00-03'
update public.bolao set modo_numeros = 'sugestoes' where id = :'bolao';
insert into public.convite(bolao_id, codigo) values (:'bolao', 'FIRMA26');
insert into public.participante(bolao_id, perfil_id, nome_curto, origem, criado_em)
values (:'bolao', :'perfil_a', 'Alice', 'app', :'agora'::timestamptz - interval '25 hours') returning id as pa \gset
insert into public.participante(bolao_id, perfil_id, nome_curto, origem, criado_em)
values (:'bolao', :'perfil_b', 'Beto', 'app', :'agora') returning id as pb \gset
insert into public.participante(bolao_id, perfil_id, nome_curto, origem, criado_em)
values (:'bolao', :'perfil_c', 'Caio', 'app', :'agora') returning id as pc \gset
insert into public.participante(bolao_id, perfil_id, nome_curto, origem, criado_em)
values (:'bolao', :'org', 'Carlos', 'app', :'agora') returning id as po \gset
insert into public.reserva(bolao_id, participante_id, expira_em, total_ct)
values (:'bolao', :'pb', :'agora'::timestamptz + interval '30 minutes', 2500) returning id as r_vencendo \gset
insert into public.reserva(bolao_id, participante_id, expira_em, total_ct)
values (:'bolao', :'pc', :'agora'::timestamptz + interval '30 minutes', 2500) returning id as r_informada \gset
insert into public.pagamento(bolao_id, reserva_id, meio, estado, valor_esperado_ct)
values (:'bolao', :'r_informada', 'pix_chave', 'informado', 2500);
insert into public.cota(bolao_id, numero, titular_id, estado, valor_ct) values
  (:'bolao', 1, :'pb', 'paga', 2500), (:'bolao', 2, :'po', 'paga', 2500), (:'bolao', 3, :'pc', 'paga', 2500);
insert into public.sugestao(bolao_id, participante_id, surpresinha) values (:'bolao', :'pc', true);
select testes.entrar_servico();
select is(interno.lembrar_reservas_vencendo(:'agora'), 1, 'vence em até 6h sem Já paguei');
select is(interno.lembrar_reservas_vencendo(:'agora'), 0, 'Review Focus 1: aviso único');
select is(interno.lembrar_abertura_sem_reserva(:'agora'), 1, 'participante sem reserva há 25h');
select is(interno.lembrar_abertura_sem_reserva(:'agora'), 0, 'Review Focus 1: abertura não duplica');
select is(interno.lembrar_sugerir_dezenas(:'agora'), 2, 'dois pagos sem sugestão; surpresinha não recebe');
select is(interno.lembrar_sugerir_dezenas(:'agora'), 0, 'Review Focus 1: sugestão não duplica');
select testes.sair();
select is((select corpo from public.notificacao where tipo = 'sugerir_dezenas' limit 1),
  'Sugira até 6 números no Bolão da Firma antes de 30/12 às 18:00.', 'prazo no fuso do concurso');
select is((select link from public.notificacao where tipo = 'abertura_sem_reserva'), '/b/FIRMA26/reservar', 'usa convite ativo');
select is((select link from public.notificacao where tipo = 'reserva_vencendo'), '/bolao/' || :'bolao' || '/pix/' || :'r_vencendo', 'link para a reserva certa');
select * from finish();
rollback;
