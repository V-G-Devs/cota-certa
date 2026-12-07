-- PGX-406: devolução de Pix divergente fora da janela e quarentena de IDs longos.
begin;
\ir _apoio/F16_cenarios.psql
select plan(28);

select testes.f16_automatico(:'b') as conexao \gset
select testes.criar_usuario('+5569999991641', 'Ana S6') as ana \gset
select testes.criar_usuario('+5569999991642', 'Duda S6') as duda \gset
select testes.criar_usuario('+5569999991643', 'Edu S6') as edu \gset
select testes.aceitar_documentos(:'ana');
select testes.aceitar_documentos(:'duda');
select testes.aceitar_documentos(:'edu');
select testes.f16_pagamento_auto(:'b', :'bruno', 1, 'pix_s6_dentro') as pg_dentro \gset
select testes.f16_pagamento_auto(:'b', :'ana', 1, 'pix_s6_finalizado') as pg_finalizado \gset
select testes.f16_pagamento_auto(:'b', :'duda', 1, 'pix_s6_expirado') as pg_expirado \gset
select testes.f16_pagamento_auto(:'b', :'edu', 1, 'pix_s6_ajustado') as pg_ajustado \gset

select is(interno.aplicar_pagamento_verificado('pix_s6_dentro', 2100, 80, now(), null), 'divergente');
select is((select count(*) from public.pagamento_cota where pagamento_id = :'pg_dentro')::int, 0,
  'S6: nenhum valor divergente é alocado dentro da janela');
select is((select count(*) from public.ajuste_cota where pagamento_id = :'pg_dentro')::int, 0,
  'S6: dentro da janela, a divergência fica para a conciliação');
select is((select count(*) from public.notificacao where tipo = 'pix_automatico_divergente'
            and destinatario_id = :'carlos')::int, 1, 'S6: aviso de divergência ao organizador');
select is((select count(*) from public.notificacao where tipo = 'pix_automatico_divergente_titular'
            and destinatario_id = :'bruno')::int, 1, 'S6: aviso de divergência ao titular');

-- A reserva inativa fica fora da janela mesmo com o bolão aberto. A chave usada
-- pelo fechamento impede outra devolução quando a conciliação processar a divergência.
update public.reserva set estado = 'expirada'
 where id = (select reserva_id from public.pagamento where id = :'pg_expirado');
select is(interno.aplicar_pagamento_verificado('pix_s6_expirado', 2000, 80, now(), null), 'divergente');
select is((select estado || '/' || valor_ct || '/' || chave_fato from public.ajuste_cota
            where pagamento_id = :'pg_expirado'), 'pendente/2000/devolucao_fora_do_jogo:' || :'pg_expirado',
  'S6: reserva inativa gera devolução com a mesma chave usada pelo fechamento');
update public.ocorrencia set estado = 'encerrada' where tipo = 'financeira' and bolao_id = :'b';

-- O instante de pagamento ainda é anterior ao corte, mas a conciliação já foi finalizada.
select testes.fechar(:'b', now() + interval '2 hours');
insert into public.fechamento (bolao_id, corte_em, entrada_canonica, entrada_hash, algoritmo_versao, finalizado_em)
values (:'b', now(), 'teste S6', extensions.digest('teste S6', 'sha256'), 'teste', now());
select is(interno.aplicar_pagamento_verificado('pix_s6_finalizado', 1900, 80, now(), null), 'divergente');
select is((select estado || '/' || valor_recebido_ct from public.pagamento where id = :'pg_finalizado'),
  'divergente/1900', 'S6: registra a divergência mesmo depois de finalizar a conciliação');
select is((select estado || '/' || valor_ct from public.ajuste_cota where pagamento_id = :'pg_finalizado'),
  'pendente/1900', 'S6: devolve o valor recebido');
-- Com a ocorrência encerrada, a própria rotina de ocorrências já aceitaria abrir outra.
update public.ocorrencia set estado = 'encerrada' where tipo = 'financeira' and bolao_id = :'b';
select is(interno.aplicar_pagamento_verificado('pix_s6_finalizado', 1900, 80, now(), null), 'divergente',
  'S6: reentrega conserva o resultado');
select is((select count(*) from public.pagamento_cota where pagamento_id = :'pg_finalizado')::int, 0,
  'S6: nenhuma cota alocada após a conciliação');
select is((select count(*) from public.ajuste_cota where pagamento_id = :'pg_finalizado')::int, 1,
  'S6: apenas uma devolução para o pagamento');
select is((select count(*) from public.evento_auditoria where bolao_id = :'b' and tipo = 'pagamento_divergente'
            and dados_publicaveis ->> 'pagamento_id' = :'pg_finalizado')::int, 1,
  'S6: uma divergência na auditoria');
select is((select count(*) from public.evento_auditoria where bolao_id = :'b' and tipo = 'devolucao_pendente'
            and dados_publicaveis ->> 'pagamento_id' = :'pg_finalizado')::int, 1,
  'S6: uma devolução na auditoria');
select is((select count(*) from public.ocorrencia where tipo = 'financeira' and bolao_id = :'b')::int, 2,
  'S6: uma ocorrência financeira por devolução nova');
select is((select count(*) from public.notificacao where tipo = 'pix_fora_do_prazo'
            and destinatario_id = :'carlos')::int, 2, 'S6: um aviso ao organizador por devolução nova');

insert into public.ajuste_cota (bolao_id, reserva_id, pagamento_id, tipo, valor_ct, estado,
  titular_origem_id, motivo, chave_fato)
select p.bolao_id, p.reserva_id, p.id, 'fora_do_jogo', 1800, 'pendente',
  r.participante_id, 'devolução já registrada', 'teste:s5:' || p.id::text
  from public.pagamento p join public.reserva r on r.id = p.reserva_id where p.id = :'pg_ajustado';
select is(interno.aplicar_pagamento_verificado('pix_s6_ajustado', 1800, 80, now(), null), 'divergente');
select is((select count(*) from public.ajuste_cota where pagamento_id = :'pg_ajustado')::int, 1,
  'S6: ajuste existente do mesmo pagamento é reaproveitado conforme S5');
select is((select count(*) from public.ocorrencia where tipo = 'financeira' and bolao_id = :'b')::int, 2,
  'S6: ajuste existente dispensa nova ocorrência');
select is((select count(*) from public.notificacao where tipo = 'pix_fora_do_prazo'
            and destinatario_id = :'carlos')::int, 2, 'S6: ajuste existente dispensa novo aviso');

select repeat('x', 200) as evento_longo \gset
select id as entrada_original from interno.registrar_entrada_webhook('abacatepay', 'dev', 'conta_s12',
  :'evento_longo', extensions.digest('original', 'sha256'), 'transparent.completed', null, '{}') \gset
select lives_ok(format($sql$select interno.registrar_entrada_webhook('abacatepay', 'dev', 'conta_s12',
  %L, extensions.digest('outro', 'sha256'), 'transparent.completed', null, '{}')$sql$, :'evento_longo'),
  'S12: ID no limite aceita quarentena');
select is((select evento_ref from public.entrada_webhook where conta_ref = 'conta_s12' and estado = 'quarentena'),
  :'evento_longo', 'S12: a quarentena guarda o ID de origem inteiro');
update public.ocorrencia set estado = 'encerrada' where tipo = 'webhook_quarentena';
select is((select id from interno.registrar_entrada_webhook('abacatepay', 'dev', 'conta_s12',
  :'evento_longo', extensions.digest('outro', 'sha256'), 'transparent.completed', null, '{}')),
  (select id from public.entrada_webhook where conta_ref = 'conta_s12' and estado = 'quarentena'),
  'S12: mesmo digest conflitante devolve a entrada de quarentena existente');
select is((select count(*) from public.entrada_webhook where conta_ref = 'conta_s12' and estado = 'quarentena')::int, 1,
  'S12: mesmo digest conflitante é guardado uma única vez');
select is((select count(*) from public.ocorrencia where tipo = 'webhook_quarentena')::int, 1,
  'S12: mesmo digest conflitante gera uma única ocorrência');
select is((select id from interno.registrar_entrada_webhook('abacatepay', 'dev', 'conta_s12',
  :'evento_longo', extensions.digest('original', 'sha256'), 'transparent.completed', null, '{}')),
  :'entrada_original'::uuid, 'S12: reentrega do original continua encontrando a entrada original');
select is((select estado from public.entrada_webhook where id = :'entrada_original'), 'recebida',
  'S12: conflito preserva o estado da entrada original');

select * from finish();
rollback;
