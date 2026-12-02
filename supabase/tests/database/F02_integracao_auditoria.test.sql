-- F02.8 (integração): cadeia de auditoria vista pelos papéis reais e detecção de adulteração.
begin;
select plan(16);
\ir _apoio/F02_cenarios.psql
select testes.dar_papel(:'b', :'bruno', 'participante');
select testes.criar_bolao(:'estranho', 'aberto', 'Bolão do Estranho') as b2 \gset
select public.registrar_evento(:'b', 'bolao_criado', :'carlos', '{"concurso":0}');
select public.registrar_evento(:'b', 'bolao_publicado', :'carlos', '{"total_cotas":40}');
select public.registrar_evento(:'b', 'cota_reservada', :'bruno', '{"cotas":[1]}');
select public.registrar_evento(:'b2', 'bolao_criado', :'estranho', '{}');
-- membros leem a cadeia do próprio bolão
select testes.entrar_como(:'bruno');
select is((select array_agg(seq order by seq) from public.evento_auditoria), array[1,2,3]::bigint[], 'participante lê a cadeia do bolão');
select is((select count(*) from public.evento_auditoria where bolao_id = :'b2')::int, 0, 'não lê a cadeia de outro bolão');
select throws_ok(format($$ insert into public.evento_auditoria (bolao_id, seq, tipo, ocorrido_em, hash_anterior, hash) values (%L, 9, 'x', now(), '\x00', '\x00') $$, :'b'), '42501', null, 'participante não insere');
select throws_ok(format($$ select public.registrar_evento(%L, 'x', null, '{}') $$, :'b'), '42501', null, 'participante não chama registrar_evento');
select throws_ok(format($$ update public.evento_auditoria set tipo = 'x' where bolao_id = %L $$, :'b'), '42501', null, 'participante não altera');
select testes.entrar_como(:'ana');
select is((select count(*) from public.evento_auditoria)::int, 0, 'não membro não lê');
select testes.entrar_anonimo();
select throws_ok($$ select seq from public.evento_auditoria $$, '42501', null, 'anon não lê');
-- service_role lê (F13), mas não escreve
select testes.entrar_servico();
select is((select count(*) from public.evento_auditoria where bolao_id = :'b')::int, 3, 'service_role lê');
select throws_ok(format($$ delete from public.evento_auditoria where bolao_id = %L $$, :'b'), '42501', null, 'service_role não apaga');
select throws_ok($$ truncate public.evento_auditoria $$, '42501', null, 'service_role não trunca');
select testes.sair();
-- detecção de adulteração: o dono desliga o trigger dentro da transação (rollback) e mexe na cadeia
alter table public.evento_auditoria disable trigger evento_auditoria_imutavel;
update public.evento_auditoria set dados_publicaveis = '{"total_cotas":41}' where bolao_id = :'b' and seq = 2;
select is(interno.primeira_quebra_cadeia(:'b'), 2::bigint, 'dados adulterados: quebra no seq 2');
update public.evento_auditoria set dados_publicaveis = '{"total_cotas":40}' where bolao_id = :'b' and seq = 2;
select is(interno.primeira_quebra_cadeia(:'b'), null::bigint, 'restaurado: íntegra');
update public.evento_auditoria set hash_anterior = decode(repeat('11', 32), 'hex') where bolao_id = :'b' and seq = 3;
select is(interno.primeira_quebra_cadeia(:'b'), 3::bigint, 'hash_anterior trocado: quebra no seq 3');
update public.evento_auditoria set hash_anterior = (select hash from public.evento_auditoria where bolao_id = :'b' and seq = 2) where bolao_id = :'b' and seq = 3;
delete from public.evento_auditoria where bolao_id = :'b' and seq = 2;
select is(interno.primeira_quebra_cadeia(:'b'), 2::bigint, 'evento apagado: falta o seq 2');
alter table public.evento_auditoria enable trigger evento_auditoria_imutavel;
select is(interno.primeira_quebra_cadeia(:'b2'), null::bigint, 'outro bolão segue íntegro');
-- cadeia segue após o vetor: registrar depois de adulteração continua a partir do último hash gravado
select is(public.registrar_evento(:'b2', 'bolao_publicado', :'estranho', '{}'), 2::bigint, 'seq continua no outro bolão');
select * from finish();
rollback;
