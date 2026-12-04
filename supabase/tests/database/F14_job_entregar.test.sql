begin;
select plan(3);
select isnt((select jobid from cron.job where jobname = 'entregar-avisos'), null, 'job agendado');
select ok((select command from cron.job where jobname = 'entregar-avisos') !~* '(bearer|token|key|secret)', 'Review Focus 5: comando sem segredo');
select is(interno.disparar_envio_push(), null, 'sem pendências não chama a Edge');
select * from finish();
rollback;
