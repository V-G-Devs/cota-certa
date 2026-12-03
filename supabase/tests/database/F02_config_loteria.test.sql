-- F02.4: config_loteria versionada, validada e imutável (unitário). Review Focus 5.
begin;
select plan(36);
select has_table('public'::name, 'config_loteria'::name);
select ok((select relrowsecurity from pg_class where oid = 'public.config_loteria'::regclass), 'RLS ligada');
select col_not_null('public', 'config_loteria', 'flags', 'flags obrigatório');
select is((select column_default from information_schema.columns where table_schema = 'public' and table_name = 'config_loteria' and column_name = 'flags')::text ~ 'passe_ligado', true, 'flags tem padrão com os três interruptores');
select lives_ok($$ select testes.inserir_config('teste', 1) $$, 'configuração padrão é válida');
-- regras de prazo
select throws_ok($$ select testes.inserir_config('teste2', 1, p_ajuste_prazos => '{"selo_apos_fechamento":"13:00:00"}') $$, 'P0001', 'config_invalida', 'selo depois da abertura das lotéricas');
select throws_ok($$ select testes.inserir_config('teste3', 1, p_ajuste_prazos => '{"selo_apos_fechamento":"02:00:00"}') $$, 'P0001', 'config_invalida', 'selo não posterior à conciliação');
select throws_ok($$ select testes.inserir_config('teste4', 1, p_ajuste_prazos => '{"fechamento_padrao":"2026-12-30T21:00:00-03:00"}') $$, 'P0001', 'config_invalida', 'padrão depois do máximo');
select throws_ok($$ select testes.inserir_config('teste5', 1, p_aliquota_ir_bp => 10001) $$, 'P0001', 'config_invalida', 'IR acima de 10000 bp');
select throws_ok($$ select testes.inserir_config('teste5b', 1, p_aliquota_ir_bp => -1) $$, 'P0001', 'config_invalida', 'IR negativo');
select throws_ok($$ select testes.inserir_config('teste6', 1, p_ajuste_prazos => '{"encerrar_sem_recebi_dias":0}') $$, 'P0001', 'config_invalida', 'encerrar sem Recebi precisa de dias > 0');
select throws_ok($$ select testes.inserir_config('teste6b', 1, p_ajuste_prazos => '{"prazo_repasse_dias":1.5}') $$, 'P0001', 'config_invalida', 'prazo de repasse precisa ser inteiro');
select throws_ok($$ select testes.inserir_config('teste8', 1, p_ajuste_prazos => '{"limite_registro":"2026-12-31T14:00:00-03:00"}') $$, 'P0001', 'config_invalida', 'limite do registro antes do alerta à equipe');
select throws_ok($$ select testes.inserir_config('teste8b', 1, p_ajuste_prazos => '{"aviso_registro_desde":"2026-12-31T15:30:00-03:00"}') $$, 'P0001', 'config_invalida', 'aviso depois do alerta à equipe');
select throws_ok($$ select testes.inserir_config('teste9', 1, p_ajuste_prazos => '{"conciliacao_duracao":"00:00:00"}') $$, 'P0001', 'config_invalida', 'conciliação precisa ser > 0');
select throws_ok($$ select testes.inserir_config('teste10', 1, p_ajuste_prazos => '{"fechamento_padrao":"2026-12-30T18:00:00"}') $$, 'P0001', 'config_invalida', 'instante sem fuso recusado');
select throws_ok($$ select testes.inserir_config('teste11', 1, p_ajuste_prazos => '{"reserva_validade":"dois dias"}') $$, 'P0001', 'config_invalida', 'duração inválida recusada');
select throws_ok($$ insert into public.config_loteria (modalidade, versao, vigencia, estado, universo, base, preco_base_ct, faixas, limites_canal, aliquota_ir_bp, limite_resgate_ct, prazo_resgate_dias, reserva_min, politicas_prazo, flags)
  select 'teste12', 1, tstzrange('2026-12-01', null), 'publicada', 60, 6, 600, faixas, limites_canal, 3000, 225920, 90, 1, politicas_prazo - 'premio_pendente', flags from testes.config_padrao_json() $$,
  'P0001', 'config_invalida', 'chave obrigatória de prazo ausente');
-- flags
select throws_ok($$ select testes.inserir_config('teste7', 1, p_ajuste_flags => '{"passe_ligado":"sim"}') $$, 'P0001', 'config_invalida', 'flag precisa ser booleana');
select throws_ok($$ insert into public.config_loteria (modalidade, versao, vigencia, estado, universo, base, preco_base_ct, faixas, limites_canal, aliquota_ir_bp, limite_resgate_ct, prazo_resgate_dias, reserva_min, politicas_prazo, flags)
  select 'teste13', 1, tstzrange('2026-12-01', null), 'publicada', 60, 6, 600, faixas, limites_canal, 3000, 225920, 90, 1, politicas_prazo, flags - 'otp_whatsapp' from testes.config_padrao_json() $$,
  'P0001', 'config_invalida', 'flag obrigatória ausente');
-- números e limites do canal
select throws_ok($$ insert into public.config_loteria (modalidade, versao, vigencia, estado, universo, base, preco_base_ct, faixas, limites_canal, aliquota_ir_bp, limite_resgate_ct, prazo_resgate_dias, reserva_min, politicas_prazo, flags)
  select 'teste14', 1, tstzrange('2026-12-01', null), 'publicada', 6, 6, 600, faixas, limites_canal, 3000, 225920, 90, 1, politicas_prazo, flags from testes.config_padrao_json() $$,
  'P0001', 'config_invalida', 'universo > base');
select throws_ok($$ select testes.inserir_config('teste15', 1, p_preco_base_ct => 0) $$, 'P0001', 'config_invalida', 'preço base > 0');
select throws_ok($$ insert into public.config_loteria (modalidade, versao, vigencia, estado, universo, base, preco_base_ct, faixas, limites_canal, aliquota_ir_bp, limite_resgate_ct, prazo_resgate_dias, reserva_min, politicas_prazo, flags)
  select 'teste16', 1, tstzrange('2026-12-01', null), 'publicada', 60, 6, 600, '[]', limites_canal, 3000, 225920, 90, 1, politicas_prazo, flags from testes.config_padrao_json() $$,
  'P0001', 'config_invalida', 'faixas não vazias');
select throws_ok($$ insert into public.config_loteria (modalidade, versao, vigencia, estado, universo, base, preco_base_ct, faixas, limites_canal, aliquota_ir_bp, limite_resgate_ct, prazo_resgate_dias, reserva_min, politicas_prazo, flags)
  select 'teste17', 1, tstzrange('2026-12-01', null), 'publicada', 60, 6, 600, faixas, jsonb_set(limites_canal, '{amigos,dezenas_min}', '7'), 3000, 225920, 90, 1, politicas_prazo, flags from testes.config_padrao_json() $$,
  'P0001', 'config_invalida', 'dezenas_min = base');
select throws_ok($$ insert into public.config_loteria (modalidade, versao, vigencia, estado, universo, base, preco_base_ct, faixas, limites_canal, aliquota_ir_bp, limite_resgate_ct, prazo_resgate_dias, reserva_min, politicas_prazo, flags)
  select 'teste18', 1, tstzrange('2026-12-01', null), 'publicada', 60, 6, 600, faixas, jsonb_set(limites_canal, '{amigos,nome_min}', '50'), 3000, 225920, 90, 1, politicas_prazo, flags from testes.config_padrao_json() $$,
  'P0001', 'config_invalida', 'nome_min <= nome_max');
-- vigência sem sobreposição entre versões publicadas
select throws_ok($$ select testes.inserir_config('teste', 2, tstzrange('2027-01-01', null)) $$, '23P01', null, 'vigências publicadas não se sobrepõem');
-- imutabilidade (Review Focus 5)
select throws_ok($$ update public.config_loteria set preco_base_ct = 700 where modalidade = 'teste' $$, 'P0001', 'config_imutavel');
select throws_ok($$ update public.config_loteria set flags = flags || '{"passe_ligado":true}' where modalidade = 'teste' $$, 'P0001', 'config_imutavel', 'flags congeladas');
select throws_ok($$ update public.config_loteria set vigencia = tstzrange('2026-11-01', upper(vigencia)) where modalidade = 'teste' $$, 'P0001', 'config_imutavel', 'início da vigência não muda');
select throws_ok($$ delete from public.config_loteria where modalidade = 'teste' $$, 'P0001', 'config_imutavel', 'publicada não se apaga');
select lives_ok($$ update public.config_loteria set vigencia = tstzrange(lower(vigencia), '2027-02-01') where modalidade = 'teste' $$, 'fechar a vigência é permitido');
-- rascunho pode mudar
select lives_ok($$ insert into public.config_loteria (modalidade, versao, vigencia, estado, universo, base, preco_base_ct, faixas, limites_canal, aliquota_ir_bp, limite_resgate_ct, prazo_resgate_dias, reserva_min, politicas_prazo, flags)
  select 'teste', 3, tstzrange('2027-03-01', null), 'rascunho', 60, 6, 600, faixas, limites_canal, 3000, 225920, 90, 1, politicas_prazo, flags from testes.config_padrao_json();
  update public.config_loteria set preco_base_ct = 650 where modalidade = 'teste' and versao = 3 $$, 'rascunho pode ser alterado');
-- acessores
select is(interno.cfg_intervalo(interno.config_atual('teste'), 'conciliacao_duracao'), interval '2 hours');
select is(interno.cfg_instante(interno.config_atual('teste'), 'abertura_lotericas'), '2026-12-31 08:00-03'::timestamptz);
select throws_ok($$ select interno.cfg_intervalo(interno.config_atual('teste'), 'nao_existe') $$, 'P0001', 'config_invalida', 'chave ausente no acessor');
select throws_ok($$ select interno.config_atual('modalidade_sem_config') $$, 'P0001', 'config_indisponivel');
select * from finish();
rollback;
