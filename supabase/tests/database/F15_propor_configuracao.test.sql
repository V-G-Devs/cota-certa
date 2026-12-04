begin;
\ir _apoio/F15_cenarios.psql
select plan(13);
grant cota_equipe to postgres with inherit true;
insert into public.equipe_papel (perfil_id, papel, db_role, motivo)
values (:'gava', 'configuracao', session_user::text, 'teste');

select public.propor_configuracao('megasena', 1, '{"aliquota_ir_bp": 2900}', now() + interval '1 hour', 'Revisão do IR') as prop \gset
select ok((select sensivel from public.config_proposta where id = :'prop'), 'IR exige revisão');
select throws_ok($$select public.propor_configuracao('megasena', 0, '{}', now() + interval '1 hour', 'Teste')$$,
  'P0001', 'versao_desatualizada');
select throws_ok($$select public.propor_configuracao('megasena', 1, '{"aliquota_ir_bp": 10001}', now() + interval '1 hour', 'Teste')$$,
  'P0001', 'aliquota_invalida');
select throws_ok($$select public.propor_configuracao('megasena', 1, '{"politicas_prazo":{"limite_registro":"2026-12-31T14:00:00-03:00"}}', now(), 'Teste')$$,
  'P0001', 'prazo_incoerente');
select throws_ok($$select public.propor_configuracao('megasena', 1, '{"politicas_prazo":{"selo_apos_fechamento":"13:00:00"}}', now(), 'Teste')$$,
  'P0001', 'prazo_incoerente', 'horário máximo do selo respeita a abertura das lotéricas');
select throws_ok($$select public.propor_configuracao('megasena', 1, '{"versao":9}', now(), 'Teste')$$,
  'P0001', 'campo_protegido');
select throws_ok($$select public.propor_configuracao('megasena', 1, '{"nao_existe":1}', now(), 'Teste')$$,
  'P0001', 'campo_desconhecido');
select throws_ok($$select public.propor_configuracao('megasena', 1, '{"faixas":[{"faixa":"sena","acertos":6},{"faixa":"quina","acertos":6}]}', now(), 'Teste')$$,
  'P0001', 'faixas_invalidas');
select throws_ok($$select public.propor_configuracao('megasena', 1, '{"preco_base_ct":0}', now(), 'Teste')$$,
  'P0001', 'valor_invalido');
select throws_ok($$select public.propor_configuracao('megasena', 1, '{"preco_base_ct":700}', now() - interval '1 second', 'Teste')$$,
  'P0001', 'vigencia_no_passado');
select public.propor_configuracao('megasena', 1, '{"politicas_prazo":{"prazo_repasse_dias":7}}', now(), 'Teste') as prazo \gset
select is((select resultante #>> '{politicas_prazo,encerrar_sem_recebi_dias}' from public.config_proposta where id = :'prazo'),
  '15', 'preserva prazos que não mudaram');
select is((select count(*) from public.config_loteria where modalidade = 'megasena'), 1::bigint, 'proposta ainda não cria versão');
select ok(not has_function_privilege('authenticated', 'public.propor_configuracao(text,int,jsonb,timestamptz,text)', 'execute'), 'app sem acesso');
select * from finish();
rollback;
