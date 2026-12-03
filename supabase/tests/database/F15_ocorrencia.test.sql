-- F15.2 (unitário): ocorrencia, ocorrencia_privado, ocorrencia_decisao (append-only), gerar_protocolo
-- e abrir_ocorrencia_sistema (idempotente por bolão e tipo enquanto aberta).
begin;
\ir _apoio/F15_cenarios.psql
select plan(46);

-- ===== estrutura =====
select has_table('public'::name, t::name) from unnest(array['ocorrencia', 'ocorrencia_privado', 'ocorrencia_decisao']) t;
select is(array(select c.relname::text from pg_class c where c.oid in ('public.ocorrencia'::regclass, 'public.ocorrencia_privado'::regclass,
  'public.ocorrencia_decisao'::regclass) and not c.relrowsecurity), '{}'::text[], 'RLS ligada nas três tabelas');
select is((select count(*) from pg_policies where schemaname = 'public' and tablename in ('ocorrencia', 'ocorrencia_privado', 'ocorrencia_decisao'))::int,
  0, 'sem política de leitura direta');
select col_default_is('public', 'ocorrencia', 'estado', 'recebida', 'estado nasce recebida');
select col_default_is('public', 'ocorrencia', 'prioridade', 'normal', 'prioridade nasce normal');
select col_default_is('public', 'ocorrencia', 'versao', '1', 'versão nasce 1');
select ok(exists (select 1 from pg_indexes where schemaname = 'public' and tablename = 'ocorrencia'
  and indexdef like '%(estado, prioridade, criada_em)%'), 'índice da fila (estado, prioridade, criada_em)');
select ok(exists (select 1 from pg_indexes where schemaname = 'public' and tablename = 'ocorrencia'
  and indexdef like '%(bolao_id, tipo)%' and indexdef like '%encerrada%'), 'índice parcial (bolao_id, tipo) das abertas');
select ok((select array['denuncia','registro_nao_declarado','alerta_montado','resultado_equipe','pagamento_divergente',
  'denuncia_troca_pix','repasse_contestado','webhook_quarentena','privacidade_exportacao'] <@ array(
    select unnest(regexp_matches(pg_get_constraintdef(oid), '''([a-z_]+)''', 'g')) from pg_constraint
     where conrelid = 'public.ocorrencia'::regclass and conname = 'ocorrencia_tipo_check')), 'tipos da reconciliação (item 30) aceitos');

-- ===== restrições =====
select throws_ok($$ insert into public.ocorrencia (protocolo, origem, tipo) values ('OC-AAAA-AAAA', 'sistema', 'tipo_x') $$, '23514', null, 'tipo fora da lista');
select throws_ok($$ insert into public.ocorrencia (protocolo, origem, tipo) values ('OC-AAAA-AAAA', 'app', 'denuncia') $$, '23514', null, 'origem fora da lista');
select throws_ok($$ insert into public.ocorrencia (protocolo, origem, tipo, estado) values ('OC-AAAA-AAAA', 'sistema', 'denuncia', 'aberta') $$, '23514', null, 'estado fora da lista');
select throws_ok($$ insert into public.ocorrencia (protocolo, origem, tipo, prioridade) values ('OC-AAAA-AAAA', 'sistema', 'denuncia', 'urgente') $$, '23514', null, 'prioridade fora da lista');
select throws_ok($$ insert into public.ocorrencia (protocolo, origem, tipo) values ('OC-ILOU-0000', 'sistema', 'denuncia') $$, '23514', null, 'protocolo fora do alfabeto Crockford');
select throws_ok($$ insert into public.ocorrencia (protocolo, origem, tipo) values ('OC-AAAA-AAAA', 'membro', 'denuncia') $$, '23514', null, 'origem membro exige autor');
select throws_ok(format($$ insert into public.ocorrencia (protocolo, origem, tipo, autor_id) values ('OC-AAAA-AAAA', 'sistema', 'denuncia', %L) $$, :'bruno'),
  '23514', null, 'origem sistema não tem autor');
select throws_ok($$ insert into public.ocorrencia (protocolo, origem, tipo) values ('OC-AAAA-AAAA', 'sistema', 'denuncia'), ('OC-AAAA-AAAA', 'sistema', 'denuncia') $$,
  '23505', null, 'protocolo único');

-- ===== gerar_protocolo =====
select matches(public.gerar_protocolo(), '^OC-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$', 'formato do protocolo');
select ok((select count(distinct public.gerar_protocolo()) from generate_series(1, 500)) = 500, 'sem colisão em 500');
select is((select count(*) from (select public.gerar_protocolo() p from generate_series(1, 300)) x where substr(p, 4) ~ '[ILOU]')::int, 0,
  'nunca usa I, L, O, U');

-- ===== abrir_ocorrencia_sistema =====
select lives_ok(format($$ select interno.abrir_ocorrencia_sistema(%L, 'registro_nao_declarado', 'critica', '{"limite":"2026-12-31T20:00:00Z"}'::jsonb) $$, :'b'), 'abre');
select is(interno.abrir_ocorrencia_sistema(:'b', 'registro_nao_declarado', 'critica', '{}'::jsonb),
  (select id from public.ocorrencia where bolao_id = :'b' and tipo = 'registro_nao_declarado'), 'idempotente por bolão e tipo');
select is((select count(*) from public.ocorrencia where bolao_id = :'b' and tipo = 'registro_nao_declarado')::int, 1, 'uma ocorrência só');
select is((select origem || '|' || estado || '|' || prioridade || '|' || (autor_id is null)::text || '|' || versao
  from public.ocorrencia where bolao_id = :'b' and tipo = 'registro_nao_declarado'), 'sistema|recebida|critica|true|1', 'origem sistema, sem autor, recebida');
select matches((select protocolo from public.ocorrencia where bolao_id = :'b' and tipo = 'registro_nao_declarado'),
  '^OC-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$', 'recebe protocolo');
select is((select p.dados from public.ocorrencia_privado p join public.ocorrencia o on o.id = p.ocorrencia_id
  where o.bolao_id = :'b' and o.tipo = 'registro_nao_declarado'), '{"limite":"2026-12-31T20:00:00Z"}'::jsonb, 'dados ficam em ocorrencia_privado');
select is((select relato from public.ocorrencia_privado p join public.ocorrencia o on o.id = p.ocorrencia_id
  where o.bolao_id = :'b' and o.tipo = 'registro_nao_declarado'), null, 'sistema não tem relato');
select is((select acao || '|' || papel || '|' || escopo || '|' || (operador_id is null)::text || '|' || (motivo is null)::text
  from public.auditoria_equipe order by seq desc limit 1), 'ocorrencia_aberta|sistema|ocorrencia:registro_nao_declarado|true|true',
  'abertura registrada na trilha da equipe, sem dados');
select is((select alvo_ref from public.auditoria_equipe order by seq desc limit 1),
  (select id from public.ocorrencia where bolao_id = :'b' and tipo = 'registro_nao_declarado'), 'trilha aponta a ocorrência por id opaco');
select is((select count(*) from public.evento_auditoria where bolao_id = :'b')::int, 0, 'fora da cadeia pública do bolão');
select isnt(interno.abrir_ocorrencia_sistema(:'b', 'alerta_montado', 'alta', '{}'::jsonb),
  (select id from public.ocorrencia where bolao_id = :'b' and tipo = 'registro_nao_declarado'), 'outro tipo, outra ocorrência');
-- encerrada: abre de novo
update public.ocorrencia set estado = 'encerrada' where bolao_id = :'b' and tipo = 'registro_nao_declarado';
select interno.abrir_ocorrencia_sistema(:'b', 'registro_nao_declarado', 'critica', '{}'::jsonb) as reaberta \gset
select is((select count(*) from public.ocorrencia where bolao_id = :'b' and tipo = 'registro_nao_declarado')::int, 2, 'depois de encerrada, abre outra');
select is((select estado from public.ocorrencia where id = :'reaberta'), 'recebida', 'a nova nasce recebida');
-- sem bolão (ex.: webhook em quarentena)
select interno.abrir_ocorrencia_sistema(null, 'webhook_quarentena', 'alta', '{"entrada_ref":"e1"}'::jsonb) as sem_bolao \gset
select is(interno.abrir_ocorrencia_sistema(null, 'webhook_quarentena', 'alta', '{}'::jsonb), :'sem_bolao'::uuid, 'sem bolão também é idempotente');
-- denúncia de membro aberta não absorve a abertura pelo sistema (o membro não pode ver o que o sistema abriu)
insert into public.ocorrencia (protocolo, origem, tipo, bolao_id, autor_id) values (public.gerar_protocolo(), 'membro', 'pagamento_divergente', :'b', :'bruno');
select isnt(interno.abrir_ocorrencia_sistema(:'b', 'pagamento_divergente', 'normal', '{}'::jsonb),
  (select id from public.ocorrencia where origem = 'membro' and bolao_id = :'b'), 'abertura do sistema não reaproveita ocorrência de membro');
-- erros
select throws_ok(format($$ select interno.abrir_ocorrencia_sistema(%L, 'tipo_x', 'normal', '{}') $$, :'b'), 'P0001', 'tipo_invalido');
select throws_ok(format($$ select interno.abrir_ocorrencia_sistema(%L, 'alerta_montado', 'urgente', '{}') $$, :'b'), 'P0001', 'prioridade_invalida');
select throws_ok($$ select interno.abrir_ocorrencia_sistema(gen_random_uuid(), 'alerta_montado', 'alta', '{}') $$, 'P0001', 'bolao_inexistente');
select throws_ok(format($$ select interno.abrir_ocorrencia_sistema(%L, 'alerta_montado', 'alta', '[1]') $$, :'b'), 'P0001', 'dados_invalidos');

-- ===== ocorrencia_decisao: append-only =====
insert into public.ocorrencia_decisao (ocorrencia_id, versao, operador_id, estado_anterior, estado_novo, motivo)
values (:'reaberta', 1, :'gava', 'recebida', 'em_triagem', 'triagem inicial');
select throws_ok($$ update public.ocorrencia_decisao set motivo = 'x' $$, 'P0001', 'auditoria_imutavel', 'decisão é append-only (update)');
select throws_ok($$ delete from public.ocorrencia_decisao $$, 'P0001', 'auditoria_imutavel', 'decisão é append-only (delete)');
select throws_ok($$ truncate public.ocorrencia_decisao $$, 'P0001', 'auditoria_imutavel', 'decisão é append-only (truncate)');
select throws_ok(format($$ insert into public.ocorrencia_decisao (ocorrencia_id, versao, operador_id, estado_anterior, estado_novo, motivo)
  values (%L, 2, %L, 'em_triagem', 'resolvida', 'x') $$, :'reaberta', :'gava'), '23514', null, 'estado novo fora da lista');
select throws_ok(format($$ insert into public.ocorrencia_decisao (ocorrencia_id, versao, operador_id, estado_anterior, estado_novo, motivo)
  values (%L, 1, %L, 'recebida', 'em_analise', 'x') $$, :'reaberta', :'gava'), '23505', null, 'uma decisão por versão');
select * from finish();
rollback;
