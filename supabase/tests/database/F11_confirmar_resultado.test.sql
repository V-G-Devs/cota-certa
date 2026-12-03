-- F11.3: confirmar_resultado com dupla confirmação sobre o mesmo hash, vínculo e divergência API × manual.
begin;
\ir _apoio/F11_cenarios.psql
select plan(12);

select testes.cenario_bolao('registrado', testes.jogos_virada(), '{1}');  -- bia entra como participante
select testes.entrar_servico();  -- caminho da Edge (claims service_role)

-- ana propõe manual (conta como 1ª); bia confirma digitando as mesmas dezenas
select (interno.propor_resultado(testes.concurso(0), 'manual', '{4,10,17,29,44,55}', '{}', null, testes.operador('ana'))).id as id \gset r_

select throws_ok(
  format($$ select interno.confirmar_resultado(%L, testes.operador('ana'), '{4,10,17,29,44,55}', '{}') $$, :'r_id'),
  'P0001', 'operador_repetido', 'mesmo operador não confirma duas vezes'
);

select throws_ok(
  format($$ select interno.confirmar_resultado(%L, testes.operador('bia'), '{4,10,17,29,44,56}', '{}') $$, :'r_id'),
  'P0001', 'conteudo_diferente', 'dezenas diferentes do hash recusadas'
);

select throws_ok(
  format($$ select interno.confirmar_resultado(%L, testes.perfil('carlos'), '{4,10,17,29,44,55}', '{}') $$, :'r_id'),
  'P0001', 'sem_permissao', 'perfil sem papel resultado recusado'
);

select is(
  (interno.confirmar_resultado(:'r_id', testes.operador('bia'), '{4,10,17,29,44,55}', '{}')).estado,
  'oficial',
  'segunda pessoa com mesmo hash promove a oficial'
);

select testes.sair();
-- vínculo registrado: bia é participante de um bolão do concurso 0 (cenário acima)
select is(
  (select vinculo ->> 'tem_vinculo' from public.resultado_confirmacao where operador_id = testes.operador('bia') and resultado_id = :'r_id'),
  'true',
  'vínculo da operadora bia registrado na confirmação'
);

-- edição: nova proposta substitui a provisória e aprovação do hash antigo falha
select testes.entrar_servico();
select (interno.propor_resultado(testes.concurso(9001), 'manual', '{1,2,3,4,5,6}', '{}', null, testes.operador('ana'))).id as id \gset v1_
select interno.propor_resultado(testes.concurso(9001), 'manual', '{1,2,3,4,5,7}', '{}', null, testes.operador('ana'));
select throws_ok(
  format($$ select interno.confirmar_resultado(%L, testes.operador('bia'), '{1,2,3,4,5,6}', '{}') $$, :'v1_id'),
  'P0001', 'versao_desatualizada', 'confirmar versão substituída falha'
);

-- API diz outra coisa e a manual não declarou divergência: fica divergente e alerta equipe
select interno.propor_resultado(testes.concurso(9002), 'api_caixa', '{1,2,3,4,5,6}', '{}');
select (interno.propor_resultado(testes.concurso(9002), 'manual', '{1,2,3,4,5,9}', '{}', null, testes.operador('ana'))).id as id \gset m_
select is(
  (interno.confirmar_resultado(:'m_id', testes.operador('bia'), '{1,2,3,4,5,9}', '{}')).estado,
  'divergente',
  'divergência API x manual sem motivo mantém divergente'
);

select testes.sair();
select is(
  (select count(*) from public.resultado where concurso_id = testes.concurso(9002) and estado = 'oficial'),
  0::bigint,
  'nenhuma versão oficial em concurso divergente'
);
select is(
  (select count(*) from public.notificacao
    where tipo = 'alerta_resultado_equipe'
      and referencia = format('concurso:%s:alerta:api_manual_divergem', testes.concurso(9002))),
  2::bigint,
  'ana e bia (equipe de resultado) avisadas pelo enfileirar_aviso'
);
select is(
  (select count(*) from public.ocorrencia where tipo = 'resultado_equipe' and origem = 'sistema'),
  1::bigint,
  'ocorrência resultado_equipe aberta pelo sistema'
);

-- Com motivo_divergencia declarado, dupla confirmação promove a oficial mesmo divergindo da API
select testes.entrar_servico();
select (interno.propor_resultado(testes.concurso(9002), 'manual', '{1,2,3,4,5,9}', '{}', null, testes.operador('ana'), 'API retornou concurso anterior')).id as id \gset m2_
select is(
  (interno.confirmar_resultado(:'m2_id', testes.operador('bia'), '{1,2,3,4,5,9}', '{}')).estado,
  'oficial',
  'com motivo_divergencia explícito, dupla confirmação promove a oficial'
);

-- Retificação: nova versão confirmada retifica a oficial anterior
select (interno.propor_resultado(testes.concurso(0), 'manual', '{4,10,17,29,44,55}', '{"sena":{"ganhadores":2,"valor_ct":100000,"base":"bruto"}}', null, testes.operador('ana'))).id as id \gset r2_
select is(
  (interno.confirmar_resultado(:'r2_id', testes.operador('bia'), '{4,10,17,29,44,55}', '{"sena":{"ganhadores":2,"valor_ct":100000,"base":"bruto"}}')).estado,
  'oficial',
  'nova dupla confirmação retifica oficial anterior e vira oficial'
);

select * from finish();
rollback;
