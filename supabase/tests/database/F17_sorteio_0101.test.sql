-- PGX-407: o sorteio da Virada 2026 (concurso 3100) é em 01/01/2027, depois do encerramento de 31/12.
-- Os prazos do registro continuam em 31/12; nada pode supor sorteio no mesmo dia do encerramento.
begin;
\ir _apoio/F14_cenarios.psql
\ir _apoio/F09_cenarios.psql
select plan(6);

select pg_temp.bolao_montado(8, 2) as montado \gset
select pg_temp.bolao_montado(8, 2) as registrado \gset
select pg_temp.marcar_direto(:'registrado', 1, 3);
update public.bolao set estado = 'registrado' where id = :'registrado';
select testes.dar_papel(:'registrado', :'perfil_a', 'participante');
select testes.dar_papel(:'registrado', (select organizador_id from public.bolao where id = :'registrado'), 'participante');
-- Depois de montar: a fixture do F09 volta o sorteio para 31/12 a cada bolão montado.
select pg_temp.concurso_sorteio('2027-01-01 20:00-03');

-- O lembrete de registro conta os dias até o limite do registro (31/12), não até o sorteio.
select is(interno.lembrar_registro('2026-12-27 09:10-03'), 0, 'quatro dias antes do limite não lembra');
select is(interno.lembrar_registro('2026-12-28 09:10-03'), 2, 'três dias antes do limite do registro já lembra');
select is(interno.lembrar_registro('2026-12-31 09:10-03'), 2, 'lembra na manhã do limite, 31/12');
select is(interno.lembrar_registro('2027-01-01 09:10-03'), 0, 'no dia do sorteio o registro já acabou');

-- "Hoje é o dia do sorteio" vai no dia do sorteio, 01/01, e não no encerramento.
select is(interno.avisar_dia_do_sorteio('2026-12-31 09:00-03'), 0, '31/12 não é o dia do sorteio');
select is(interno.avisar_dia_do_sorteio('2027-01-01 09:00-03'), 4, 'aviso na manhã de 01/01');

select * from finish();
rollback;
