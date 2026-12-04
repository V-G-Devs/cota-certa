begin;
\ir _apoio/F14_cenarios.psql
\ir _apoio/F09_cenarios.psql
select plan(26);
\set agora '2026-12-30 19:39:30-03'
select testes.dar_papel(:'bolao', :'perfil_a', 'coorganizador');
update public.bolao set estado = 'fechado', conciliacao_ate = '2026-12-30 20:00-03' where id = :'bolao';
insert into public.participante(bolao_id, perfil_id, nome_curto, origem)
values (:'bolao', :'perfil_b', 'Beto', 'app') returning id as pb \gset
insert into public.reserva(bolao_id, participante_id, expira_em, total_ct)
values (:'bolao', :'pb', '2026-12-30 20:00-03', 2500) returning id as reserva \gset
insert into public.pagamento(bolao_id, reserva_id, meio, estado, valor_esperado_ct)
values (:'bolao', :'reserva', 'pix_chave', 'informado', 2500);

select is(interno.lembrar_conciliacao_acabando(:'agora'::timestamptz), 2, 'organizador e co-organizador');
select is((select titulo from public.notificacao where tipo = 'conciliacao_acabando' limit 1),
  'Faltam 20 min para confirmar os pagos', 'minutos arredondados para baixo');
select is(interno.lembrar_conciliacao_acabando(:'agora'), 0, 'Review Focus 1: cron não duplica');
delete from public.notificacao where bolao_id = :'bolao' and tipo = 'conciliacao_acabando';
update public.reserva set estado = 'expirada' where id = :'reserva';
select is(interno.lembrar_conciliacao_acabando(:'agora'), 0, 'reserva expirada fica de fora');
update public.reserva set estado = 'ativa', expira_em = '2026-12-30 18:00-03' where id = :'reserva';
select is(interno.lembrar_conciliacao_acabando('2026-12-30 19:29:59-03'), 0, 'mais de 30 minutos antes');
select is(interno.lembrar_conciliacao_acabando('2026-12-30 20:00-03'), 0, 'conciliação encerrada');
select is(interno.lembrar_conciliacao_acabando('2026-12-30 19:30-03'), 2, 'limite de 30 minutos inclui reserva mantida ativa na conciliação');

select pg_temp.bolao_montado(8, 2) as montado \gset
select pg_temp.bolao_montado(8, 2) as registrado \gset
select pg_temp.marcar_direto(:'registrado', 1, 3);
update public.bolao set estado = 'registrado' where id = :'registrado';
select testes.dar_papel(:'registrado', :'perfil_a', 'participante');
select testes.dar_papel(:'registrado', (select organizador_id from public.bolao where id = :'registrado'), 'participante');
select is(interno.lembrar_registro('2026-12-27 09:10-03'), 0, 'fora dos três dias anteriores');
select is(interno.lembrar_registro('2026-12-31 09:10-03'), 2, 'lembrete de manhã no dia do sorteio');
select is(interno.lembrar_registro('2026-12-31 09:15-03'), 0, 'Review Focus 1: lembrete uma vez por dia');
select is(interno.lembrar_registro('2026-12-31 10:10-03'), 0, 'fora da hora configurada');
select is(interno.avisar_dia_do_sorteio('2026-12-31 08:59-03'), 0, 'antes da hora configurada');
select is(interno.avisar_dia_do_sorteio('2026-12-31 20:00-03'), 0, 'no horário do sorteio já não avisa');
select is(interno.avisar_dia_do_sorteio('2026-12-31 09:00-03'), 4, 'membros e organizador do bolão registrado');
select ok((select bool_and(corpo like 'Seus 3 jogos%') from public.notificacao where tipo = 'dia_do_sorteio'), 'conta só os jogos registrados');
select is(interno.avisar_dia_do_sorteio('2026-12-31 10:00-03'), 0, 'Review Focus 1: manhã do sorteio não duplica');

insert into public.config_loteria
select (pg_catalog.jsonb_populate_record(null::public.config_loteria, pg_catalog.to_jsonb(c) ||
  pg_catalog.jsonb_build_object('id', gen_random_uuid(), 'versao', 999, 'estado', 'rascunho',
    'hora_lembrete_registro', '10:30', 'hora_aviso_dia_sorteio', '10:30'))).*
from public.config_loteria c join public.bolao b on b.config_versao_id = c.id and b.id = :'montado'
returning id as cfg \gset
update public.bolao set config_versao_id = :'cfg' where id = :'montado';
select is(interno.lembrar_registro('2026-12-30 09:10-03'), 0, 'versão congelada pode alterar o início da janela');
select is(interno.lembrar_registro('2026-12-30 10:35-03'), 2, 'usa a hora local da configuração');
update public.bolao set config_versao_id = :'cfg' where id = :'registrado';
delete from public.notificacao where bolao_id = :'registrado' and tipo = 'dia_do_sorteio';
select is(interno.avisar_dia_do_sorteio('2026-12-31 10:29-03'), 0, 'versão congelada pode adiar o aviso do sorteio');
select is(interno.avisar_dia_do_sorteio('2026-12-31 10:30-03'), 4, 'aviso do sorteio começa na hora local configurada');

set local cota.ambiente = 'teste';
update public.concurso set encerra_apostas_em = '2026-12-31 16:30-03' where modalidade = 'megasena' and numero = 0;
set local cota.agora = '2026-12-31 15:30-03';
select interno.alertar_registro_pendente();
select ok((select bool_and(corpo like '%até%16:30%')
  from public.notificacao where tipo = 'registro_pendente' and bolao_id = :'montado'), 'antes do encerramento informa o prazo configurado');
set local cota.agora = '2026-12-31 16:30-03';
select interno.alertar_registro_pendente();
select ok((select bool_and(corpo like '%apostas já encerraram%' and corpo not like '%até%')
  from public.notificacao where tipo = 'registro_pendente' and bolao_id = :'montado' and referencia like '%T16'), 'no encerramento orienta a declarar jogos não registrados');
select is((select schedule from cron.job where jobname = 'lembretes' and active), '*/5 * * * *', 'fumaça: job ativo a cada cinco minutos');
select is((select command from cron.job where jobname = 'lembretes'),
  'select interno.executar_lembretes()', 'Review Focus 5: pg_cron guarda só a chamada SQL');
select ok(pg_catalog.has_function_privilege('service_role', 'interno.executar_lembretes(timestamptz)', 'execute')
  and not pg_catalog.has_function_privilege('authenticated', 'interno.executar_lembretes(timestamptz)', 'execute')
  and not pg_catalog.has_function_privilege('anon', 'interno.executar_lembretes(timestamptz)', 'execute'),
  'só service_role entre os papéis da API pode executar o job');
select is(interno.executar_lembretes('2027-01-01 09:00-03'),
  '{"reserva_vencendo":0,"abertura_sem_reserva":0,"sugerir_dezenas":0,"conciliacao_acabando":0,"lembrete_registro":0,"dia_do_sorteio":0}'::jsonb,
  'job retorna os seis contadores sem criar avisos em 01/01');
select * from finish();
rollback;
