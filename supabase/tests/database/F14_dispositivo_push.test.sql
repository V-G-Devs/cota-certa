begin;
\ir _apoio/F14_cenarios.psql
select plan(15);
select interno.enfileirar_aviso(:'perfil_a', 'cota_confirmada', :'bolao', 'a:1') as aviso_a \gset
select interno.enfileirar_aviso(:'perfil_c', 'cota_confirmada', :'bolao', 'c:1') as aviso_c \gset
\set assinatura '{"endpoint":"https://push.exemplo/abc","keys":{"p256dh":"teste-chave","auth":"teste-auth"}}'
select testes.entrar_como(:'perfil_a');
select throws_ok($$select public.registrar_dispositivo('{"endpoint":"http://x"}')$$, 'P0001', 'assinatura_invalida', 'rejeita assinatura incompleta');
select public.registrar_dispositivo(:'assinatura', 'Chrome') as disp_a \gset
select isnt(:'disp_a'::uuid, null, 'registra assinatura');
select throws_ok('select * from public.dispositivo_push', '42501', null, 'cliente não lê dispositivos');
select throws_ok('select interno.lote_push_pendente()', '42501', null, 'cliente não usa o lote');
select testes.entrar_como(:'perfil_b');
select public.remover_dispositivo('https://push.exemplo/abc');
select testes.sair();
select ok((select ativo from public.dispositivo_push where id = :'disp_a'), 'outro perfil não desativa');
select testes.entrar_servico();
select interno.lote_push_pendente(100) as lote \gset
select is(jsonb_array_length(:'lote'::jsonb), 1, 'lote tem apenas o aviso de A');
select is(:'lote'::jsonb#>>'{0,dispositivos,0,auth}', 'teste-auth', 'lote decifra as chaves');
select is(interno.lote_push_pendente(100), '[]'::jsonb, 'lote já reservado não é reenviado');
select testes.sair();
select is((select estado from public.notificacao where id = :'aviso_c'), 'sem_dispositivo', 'C sem dispositivo');
select jsonb_build_array(jsonb_build_object('notificacao_id', :'aviso_a', 'dispositivo_id', :'disp_a', 'status', 'erro')) as erro \gset
select interno.registrar_resultado_push(:'erro');
select interno.registrar_resultado_push(:'erro');
select is((select tentativas from public.notificacao where id = :'aviso_a'), 1, 'resultado repetido não consome tentativa');
select is((select proxima_tentativa_em from public.notificacao where id = :'aviso_a'), now() + interval '1 minute', 'primeira retentativa em um minuto');
update public.notificacao set proxima_tentativa_em = now() where id = :'aviso_a';
select interno.lote_push_pendente(100);
select interno.registrar_resultado_push(jsonb_build_array(jsonb_build_object('notificacao_id', :'aviso_a', 'dispositivo_id', :'disp_a', 'status', 'expirado')));
select is((select ativo from public.dispositivo_push where id = :'disp_a'), false, 'Review Focus 3: assinatura expirada desativa');
select is((select estado from public.notificacao where id = :'aviso_a'), 'sem_dispositivo', 'aviso continua na caixa');
select testes.entrar_como(:'perfil_b');
select is(public.registrar_dispositivo(:'assinatura'), :'disp_a'::uuid, 'endpoint mudou de conta, sem duplicar');
select testes.sair();
select is((select perfil_id from public.dispositivo_push where id = :'disp_a' and ativo), :'perfil_b'::uuid, 'reativado para a nova conta');
select * from finish();
rollback;
