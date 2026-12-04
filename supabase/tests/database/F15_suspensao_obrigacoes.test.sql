-- L-68: a suspensão do bolão pausa convite e novas reservas. Quem já reservou continua
-- podendo informar o Pix feito e desistir com devolução enquanto o bolão está aberto.
begin;
\ir _apoio/F15_cenarios.psql
\ir _apoio/F08_cenarios.psql
select plan(5);
set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 17:00:00-03';

select pg_temp.bolao_fechavel(3, 0, 0, 600) as aberto \gset
select r.id as reserva_a, pa.perfil_id as perfil_a
  from public.reserva r join public.participante pa on pa.id = r.participante_id
 where r.bolao_id = :'aberto' order by r.id limit 1 \gset
select r.id as reserva_b, pa.perfil_id as perfil_b
  from public.reserva r join public.participante pa on pa.id = r.participante_id
 where r.bolao_id = :'aberto' order by r.id offset 1 limit 1 \gset
select codigo as convite from public.convite where bolao_id = :'aberto' \gset
select interno.abrir_ocorrencia_sistema(:'aberto', 'registro_nao_declarado', 'normal', '{}') as o \gset
insert into public.suspensao (ocorrencia_id, alvo_tipo, alvo_id, acoes_bloqueadas, motivo, autor_id, vigente_desde)
values (:'o', 'bolao', :'aberto', array['convite', 'reserva'], 'Teste', :'gava', interno.agora() - interval '1 minute');

select testes.entrar_como(:'perfil_a');
select lives_ok(format($$select public.informar_pagamento(%L)$$, :'reserva_a'),
  'Pix já feito pode ser informado com o bolão suspenso');
select is((select estado from public.pagamento where reserva_id = :'reserva_a' order by criado_em desc limit 1),
  'informado', 'pagamento fica informado para a conciliação');
select testes.sair();

select testes.entrar_como(:'perfil_b');
select lives_ok(format($$select public.registrar_desistencia(%L, 'Quero sair', 'desiste-suspenso-1')$$, :'reserva_b'),
  'desistência segue com o bolão suspenso');
select testes.sair();

select testes.aceitar_documentos(:'bruno');
select testes.entrar_como(:'bruno');
select throws_ok(format($$select public.reservar_cotas(%L,1,'Bruno',null,true,1,'reserva-suspensa-2')$$, :'convite'),
  'P0001', 'bolao_suspenso', 'nova reserva continua pausada');
select testes.sair();
select throws_ok(format($$select interno.exigir_sem_suspensao(%L,%L)$$, :'bruno', :'aberto'), 'P0001', 'bolao_suspenso',
  'chamada direta do gancho continua bloqueando');
select * from finish();
rollback;
