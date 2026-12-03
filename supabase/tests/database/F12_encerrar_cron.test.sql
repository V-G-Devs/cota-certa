begin;
\ir _apoio/F12_cenarios.psql
select plan(17);

select testes.bolao_rateavel(3, false) as sem_premio \gset
select throws_ok(format('select testes.rateio_final(%L,100)', :'sem_premio'),
  'P0001', 'sem_premio', 'líquido informado não cria prêmio para jogos sem acertos válidos');
select is(interno.encerrar_bolao(:'sem_premio'), true, 'sem prêmio encerra sem repasses');
select is((select estado from public.bolao where id = :'sem_premio'), 'encerrado', 'estado encerrado');
select is((select dados_publicaveis->>'motivo' from public.evento_auditoria where bolao_id = :'sem_premio'
  and tipo = 'bolao_encerrado'), 'sem_premio', 'motivo publicado no histórico');

select testes.bolao_rateavel(3) as bolao \gset
select organizador_id as org from public.bolao where id = :'bolao' \gset
select testes.perfil('Co F12') as co \gset
select testes.dar_papel(:'bolao', :'co', 'coorganizador');
select testes.rateio_final(:'bolao', 100) as rateio \gset
select testes.entrar_como(:'org');
select public.confirmar_rateio(:'bolao', :'rateio', 'confirmar-rotina');
select testes.sair();
update public.rateio set confirmado_em = now() - interval '6 days' where id = :'rateio';
update public.premio_participante set estado = 'recebido'
  where rateio_id = :'rateio' and valor_ct = 67;
select interno.rotina_premios(now());
select is((select count(*) from public.notificacao where bolao_id = :'bolao'
  and tipo = 'premio_pendente' and destinatario_id = :'co'), 1::bigint, 'co-organizador recebe um aviso de atraso');
select interno.rotina_premios(now());
select is((select count(*) from public.notificacao where bolao_id = :'bolao'
  and tipo = 'premio_pendente' and destinatario_id = :'co'), 1::bigint, 'rotina é idempotente no mesmo dia');
select interno.rotina_premios(now() + interval '1 day');
select is((select count(*) from public.notificacao where bolao_id = :'bolao'
  and tipo = 'premio_pendente' and destinatario_id = :'co'), 1::bigint, 'co-organizador recebe somente uma escalada');

select testes.arquivo_premio(:'bolao', 'comprovante_repasse') as prova \gset
update public.premio_participante set estado = 'recebido' where rateio_id = :'rateio';
update public.premio_participante set estado = 'contestado' where rateio_id = :'rateio' and valor_ct = 33;
select is(interno.encerrar_bolao(:'bolao'), false, 'contestação impede encerramento');
update public.premio_participante set estado = 'enviado', comprovante_id = :'prova', enviado_em = now() - interval '10 days'
  where rateio_id = :'rateio' and valor_ct = 33;
select is(interno.encerrar_bolao(:'bolao'), false, '10 dias não bastam sem Recebi');
update public.premio_participante set enviado_em = now() - interval '16 days'
  where rateio_id = :'rateio' and valor_ct = 33;
select is(interno.encerrar_bolao(:'bolao'), true, 'encerra com comprovante depois de 15 dias');
select is((select nao_confirmado_pelo_participante from public.premio_participante
  where rateio_id = :'rateio' and valor_ct = 33), true, 'registra que o destinatário não confirmou');

select testes.bolao_rateavel(3) as todos \gset
select organizador_id as org_todos from public.bolao where id = :'todos' \gset
select testes.rateio_final(:'todos', 0) as rateio_todos \gset
select testes.entrar_como(:'org_todos');
select public.confirmar_rateio(:'todos', :'rateio_todos', 'confirmar-todos');
select testes.sair();
select is(interno.encerrar_bolao(:'todos'), true, 'todos recebidos encerram sem espera');

select testes.bolao_rateavel(3) as bloqueado, testes.bolao_rateavel(3) as elegivel \gset
update public.bolao set registro_nao_declarado_em = now() where id = :'bloqueado';
select ok(not exists(select 1 from interno.boloes_para_estimar() b where b = :'bloqueado'), 'não estima com registro não declarado');
select ok(exists(select 1 from interno.boloes_para_estimar() b where b = :'elegivel'), 'agenda a estimativa de bolão premiado');

select id as resultado_elegivel from public.resultado where concurso_id = (
  select concurso_id from public.bolao where id = :'elegivel'
) \gset
select organizador_id as org_elegivel from public.bolao where id = :'elegivel' \gset
select testes.arquivo_premio(:'elegivel', 'comprovante_resgate') as resgate_elegivel \gset
select testes.calculo_rateio(:'elegivel', 83999) || jsonb_build_object(
  'recebido_ct', 83999, 'liquido_est_ct', 84000,
  'bruto_ct', 120000, 'ir_ct', 36000, 'comprovante_id', :'resgate_elegivel'
) as final_adiantado \gset
select throws_ok(format('select interno.calcular_rateio(%L,%L,''liquido_informado'',%L,%L)',
  :'elegivel', :'resultado_elegivel', :'final_adiantado', :'org_elegivel'),
  'P0001', 'justificativa_obrigatoria', 'diferença exige justificativa mesmo antes do cron');

select testes.bolao_rateavel(3) as sem_cotas \gset
delete from public.cota_elegivel where fechamento_id = (
  select id from public.fechamento where bolao_id = :'sem_cotas'
);
select ok(not exists(select 1 from interno.boloes_para_estimar() b where b = :'sem_cotas'),
  'estimativa sem cotas não ocupa a fila');
select interno.disparar_estimativas_rateio();
select ok(exists(select 1 from public.ocorrencia where bolao_id = :'sem_cotas' and tipo = 'resultado_equipe'),
  'bolão premiado sem cotas abre pendência para a equipe');

select * from finish();
rollback;
