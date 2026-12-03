-- F02.4/F02.5 (integração): config_loteria e concurso vistos pelos papéis reais. D-13.17.
begin;
select plan(14);
select testes.inserir_config('integ', 1) as cfg \gset
insert into public.config_loteria (modalidade, versao, vigencia, estado, universo, base, preco_base_ct, faixas, limites_canal, aliquota_ir_bp, limite_resgate_ct, prazo_resgate_dias, reserva_min, politicas_prazo, flags)
  select 'integ', 2, tstzrange('2028-01-01', null), 'rascunho', 60, 6, 600, faixas, limites_canal, 3000, 225920, 90, 1, politicas_prazo, flags from testes.config_padrao_json();
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
-- anon: lê só versões publicadas
select testes.entrar_anonimo();
select is((select array_agg(versao order by versao) from public.config_loteria where modalidade = 'integ'), array[1], 'anon vê a publicada e não o rascunho');
select throws_ok($$ update public.config_loteria set motivo = 'x' $$, '42501', null, 'anon não altera');
select is((select nome from public.concurso where modalidade = 'megasena' and numero = 0), 'Mega da Virada 2026', 'anon lê o concurso da Virada');
select throws_ok($$ update public.concurso set status = 'sorteado' $$, '42501', null, 'anon não altera concurso');
-- authenticated
select testes.entrar_como(:'carlos');
select is((select array_agg(versao order by versao) from public.config_loteria where modalidade = 'integ'), array[1], 'authenticated vê só a publicada');
select throws_ok($$ insert into public.config_loteria (modalidade, versao, vigencia, estado, flags) values ('x', 1, tstzrange(now(), null), 'rascunho', '{}') $$, '42501', null, 'authenticated não insere');
select throws_ok($$ select interno.config_atual('integ') $$, '42501', null, 'authenticated não chama interno.config_atual');
select is((select count(*) from public.concurso where modalidade = 'megasena')::int, 1, 'authenticated lê o concurso');
select throws_ok($$ insert into public.concurso (config_id, modalidade, numero, nome, fuso, encerra_apostas_em, sorteio_previsto_em, origem_calendario) select config_id, modalidade, 99, 'x', fuso, encerra_apostas_em, sorteio_previsto_em, 'x' from public.concurso limit 1 $$, '42501', null, 'authenticated não cria concurso');
-- service_role: nem a Edge altera a configuração por UPDATE (D-13.17)
select testes.entrar_servico();
select throws_ok($$ update public.config_loteria set motivo = 'x' where modalidade = 'integ' $$, '42501', null, 'service_role não altera');
select throws_ok($$ delete from public.config_loteria where modalidade = 'integ' $$, '42501', null, 'service_role não apaga');
select throws_ok($$ insert into public.config_loteria (modalidade, versao, vigencia, estado, flags) values ('x', 1, tstzrange(now(), null), 'rascunho', '{}') $$, '42501', null, 'service_role não insere');
select testes.sair();
-- equipe pelo SQL lê (as RPCs de configuração são da F15)
-- postgres não é superusuário no Supabase: concede a si o SET em cota_equipe (desfeito no rollback)
grant cota_equipe to postgres with inherit false, set true;
grant usage on schema extensions to cota_equipe;  -- só para o pgTAP rodar sob o papel (rollback)
set local role cota_equipe;
select throws_ok($$ update public.config_loteria set motivo = 'x' where modalidade = 'integ' $$, '42501', null, 'cota_equipe não altera por UPDATE direto');
reset role;
select is((select motivo from public.config_loteria where id = :'cfg'), 'teste', 'configuração intacta');
select * from finish();
rollback;
