begin;
\ir _apoio/F09_cenarios.psql
select plan(21);

select pg_temp.bolao_montado(8, 2) as bolao \gset
select pg_temp.bolao_montado(8, 2) as bolao_registrado \gset
update public.bolao set estado = 'registrado' where id = :'bolao_registrado';
select pg_temp.marcar_direto(:'bolao', 1, 2);
set local cota.agora = '2026-12-31 11:59-03';
select is(interno.alertar_registro_pendente(), 0, 'antes das 12:00 nada');

set local cota.agora = '2026-12-31 12:00-03';
select is(interno.alertar_registro_pendente(), 1, 'aviso às 12:00');
select is((select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'registro_pendente'), 2::bigint,
  'organizador e co-organizador recebem o aviso');
set local cota.agora = '2026-12-31 12:30-03';
select is(interno.alertar_registro_pendente(), 0, 'aviso deduplicado por hora');

set local cota.agora = '2026-12-31 14:59-03';
select is(interno.alertar_registro_pendente(), 1, 'hora seguinte recebe novo aviso');
select is((select count(*) from public.ocorrencia where bolao_id = :'bolao'), 0::bigint, 'equipe não recebe antes das 15:00');
set local cota.agora = '2026-12-31 15:00-03';
select is(interno.alertar_registro_pendente(), 1, 'horário configurado para alerta à equipe');
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'registro_pendente_avisado'
  and dados_publicaveis->>'destino' = 'equipe'), 1::bigint, 'trilha do alerta à equipe');
select is((select count(*) from public.ocorrencia where bolao_id = :'bolao' and tipo = 'alerta_montado' and prioridade = 'alta'),
  1::bigint, 'ocorrência de prioridade alta');
set local cota.agora = '2026-12-31 15:20-03';
select is(interno.alertar_registro_pendente(), 0, 'repetição na mesma hora sem novo aviso');
select is((select count(*) from cron.job where jobname = 'alertar_registro' and schedule = '* * * * *' and active),
  1::bigint, 'fumaça: cron de alertas ativo a cada minuto');
select is((select count(*) from public.notificacao where bolao_id = :'bolao_registrado' and tipo = 'registro_pendente'),
  0::bigint, 'bolão registrado não recebe aviso');

set local cota.agora = '2026-12-31 19:59-03';
select is(interno.marcar_registro_nao_declarado(:'bolao'), false, 'não marca antes do sorteio');
set local cota.agora = '2026-12-31 20:04-03';
select is(interno.alertar_registro_pendente(), 0, 'job atrasado marca sem enviar lembrete fora de hora');
select is((select estado from public.bolao where id = :'bolao'), 'montado', 'sinalização mantém estado montado');
select is((select registro_nao_declarado_em from public.bolao where id = :'bolao'),
  '2026-12-31 20:00-03'::timestamptz, 'usa o horário persistido do sorteio');
select is((select count(*) from public.ocorrencia where bolao_id = :'bolao' and tipo = 'registro_nao_declarado'
  and prioridade = 'critica' and origem = 'sistema'), 1::bigint, 'ocorrência crítica pela F15');
select is(interno.marcar_registro_nao_declarado(:'bolao'), false, 'nova chamada não marca duas vezes');
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'registro_nao_declarado'
  and dados_publicaveis->>'registrados' = '2' and dados_publicaveis->>'total_jogos' = '8'),
  1::bigint, 'evento único registra contagens mesmo com marcações parciais');
select throws_ok(format('select interno.exigir_registro_declarado(%L)', :'bolao'),
  'P0001', 'registro_nao_declarado', 'rateio bloqueado');
select lives_ok(format('select interno.exigir_registro_declarado(%L)', :'bolao_registrado'), 'bolão registrado segue sem bloqueio');

select * from finish();
rollback;
