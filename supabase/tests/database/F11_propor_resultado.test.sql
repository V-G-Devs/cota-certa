-- F11.2: propor_resultado (API e manual) com validação, ordenação, idempotência e versões.
begin;
\ir _apoio/F11_cenarios.psql
select plan(10);

select testes.entrar_servico();  -- caminho da Edge (claims service_role)

select throws_ok(
  $$ select interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,4,10,17,29,44}', '{}') $$,
  'P0001', 'resultado_invalido', 'recusa dezena repetida'
);

select throws_ok(
  $$ select interno.propor_resultado(testes.concurso(0), 'api_caixa', '{0,4,10,17,29,44}', '{}') $$,
  'P0001', 'resultado_invalido', 'recusa dezena 0 fora de 1..60'
);

select throws_ok(
  $$ select interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,10,17,29,44,61}', '{}') $$,
  'P0001', 'resultado_invalido', 'recusa dezena 61 fora de 1..60'
);

select throws_ok(
  $$ select interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,10,17,29,44}', '{}') $$,
  'P0001', 'resultado_invalido', 'recusa menos de 6 dezenas'
);

select is(
  (interno.propor_resultado(testes.concurso(0), 'api_caixa', '{55,4,10,17,29,44}', '{}')).dezenas,
  '{4,10,17,29,44,55}'::smallint[],
  'grava ordenado'
);

select testes.sair();
select is(
  (select count(*) from public.resultado where concurso_id = testes.concurso(0)),
  1::bigint,
  'criou uma versão da API'
);

select testes.entrar_servico();
select interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,10,17,29,44,55}', '{}');
select testes.sair();
select is(
  (select count(*) from public.resultado where concurso_id = testes.concurso(0)),
  1::bigint,
  'idempotente para mesma origem e conteudo_hash'
);

select testes.entrar_servico();
select throws_ok(
  $$ select interno.propor_resultado(testes.concurso(0), 'manual', '{4,10,17,29,44,55}', '{}', null, testes.perfil('carlos')) $$,
  'P0001', 'sem_permissao', 'manual exige papel resultado'
);

select interno.propor_resultado(testes.concurso(0), 'manual', '{4,10,17,29,44,55}', '{}', null, testes.operador('ana'));
select testes.sair();
select is(
  (select count(*)
     from public.resultado_confirmacao rc
     join public.resultado r on r.id = rc.resultado_id
    where r.origem = 'manual' and r.concurso_id = testes.concurso(0)),
  1::bigint,
  'proponente conta como primeira confirmação'
);

-- Edição manual substitui a versão manual provisória anterior, sem substituir a versão da API
select testes.entrar_servico();
select interno.propor_resultado(testes.concurso(0), 'manual', '{1,2,3,4,5,6}', '{}', null, testes.operador('ana'));
select testes.sair();
select is(
  (select count(*) from public.resultado
    where concurso_id = testes.concurso(0) and origem = 'manual' and estado = 'substituido'),
  1::bigint,
  'edição manual substitui proposta manual anterior'
);

select * from finish();
rollback;
