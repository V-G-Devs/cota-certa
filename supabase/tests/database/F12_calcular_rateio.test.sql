begin;
\ir _apoio/F12_cenarios.psql
select plan(11);

select testes.cenario_bolao('montado_nao_declarado', testes.jogos_virada(), '{}') as bloqueado \gset
select throws_ok(format(
  'select interno.calcular_rateio(%L, null, ''estimativa'', ''{}'')', :'bloqueado'),
  'P0001', 'registro_nao_declarado', 'bloqueio anterior à validação do estado');

select testes.bolao_rateavel(36) as bolao \gset
select id as resultado from public.resultado where concurso_id = (
  select concurso_id from public.bolao where id = :'bolao'
) \gset
select organizador_id as org from public.bolao where id = :'bolao' \gset
select testes.perfil('Co F12') as co \gset
select testes.dar_papel(:'bolao', :'co', 'coorganizador');
select testes.arquivo_premio(:'bolao', 'comprovante_resgate') as arquivo \gset
select testes.calculo_rateio(:'bolao', 84000) ||
  '{"bruto_ct":120000,"ir_ct":36000,"liquido_est_ct":84000}'::jsonb as estimativa \gset
select testes.calculo_rateio(:'bolao', 83999) ||
  jsonb_build_object('recebido_ct',83999,'comprovante_id', :'arquivo') as final \gset

select is(interno.ler_entrada_rateio(:'bolao')->'contagens',
  '{"sena":0,"quina":2,"quadra":40}'::jsonb, 'conta apenas jogos registrados');
select testes.entrar_servico();
select id as estimado from interno.calcular_rateio(:'bolao', :'resultado', 'estimativa', :'estimativa') \gset
select is((select array[bruto_ct, ir_ct, liquido_est_ct] from
  interno.calcular_rateio(:'bolao', :'resultado', 'estimativa', :'estimativa')),
  array[120000,36000,84000]::bigint[], 'estima bruto, IR e líquido');
select is((select id from interno.calcular_rateio(:'bolao', :'resultado', 'estimativa', :'estimativa')),
  :'estimado'::uuid, 'repetição devolve a mesma estimativa');
select throws_ok(format(
  'select interno.calcular_rateio(%L,%L,''liquido_informado'',%L,%L)',
  :'bolao', :'resultado', :'final', :'org'),
  'P0001', 'justificativa_obrigatoria', 'diferença exige justificativa');

select :'final'::jsonb || '{"justificativa":"Tarifa do banco"}'::jsonb as justificado \gset
select throws_ok(format(
  'select interno.calcular_rateio(%L,%L,''liquido_informado'',%L,%L)',
  :'bolao', :'resultado', :'justificado', :'co'),
  'P0001', 'sem_permissao', 'co-organizador não registra resgate');
select jsonb_set(jsonb_set(:'justificado', '{parcelas,10,valor_ct}', '2333'),
  '{parcelas,11,valor_ct}', '2334') as adulterado \gset
select throws_ok(format(
  'select interno.calcular_rateio(%L,%L,''liquido_informado'',%L,%L)',
  :'bolao', :'resultado', :'adulterado', :'org'),
  'P0001', 'rateio_inconsistente', 'mesma soma com desempate adulterado é recusada');

select id as rateio, diferenca_ct as diferenca
  from interno.calcular_rateio(:'bolao', :'resultado', 'liquido_informado', :'justificado', :'org') \gset
select testes.sair();
select is(:'diferenca'::bigint, -1::bigint, 'diferença em centavos');
select is((select sum(valor_ct) from public.premio_cota where rateio_id = :'rateio'),
  83999::numeric, 'fecha a soma ao centavo');
select is((select count(*) from public.premio_cota where rateio_id = :'rateio'),
  36::bigint, 'uma parcela por cota');

insert into public.ajuste_cota (bolao_id, cota_id, tipo, estado, valor_ct, valor_devolvido_ct, chave_fato)
select bolao_id, id, 'desistencia', 'devolvido', valor_ct, valor_ct, 'f12-desistencia'
from public.cota where bolao_id = :'bolao' and numero = 36;
select is(jsonb_array_length(interno.ler_entrada_rateio(:'bolao')->'cotas'),
  35, 'cota reembolsada sai do rateio');

select * from finish();
rollback;

