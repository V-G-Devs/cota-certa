-- F16.1: beta fechado do AbacatePay sobre config_loteria.flags e modelo do Passe desligado (D-07, D-08).
begin;
\ir _apoio/F16_cenarios.psql
select plan(16);

select is(interno.recurso_ligado(null, 'abacatepay_beta'), false, 'beta desligado no seed');
select is(interno.recurso_ligado(null, 'passe_ligado'), false, 'Passe desligado (D-08)');
select is(public.no_beta_abacatepay(:'carlos'), false, 'sem recurso, ninguém está no beta');

-- Habilitar exige operador de configuração (operador_sql usa session_user: troca-se o db_role).
update public.equipe_papel set db_role = 'eq_ninguem' where perfil_id = :'gava';
select throws_ok(format($$select interno.habilitar_beta_abacatepay(%L, true, 'teste')$$, :'carlos'),
  'P0001', null, 'sem papel de configuração não habilita');
update public.equipe_papel set db_role = session_user::text where perfil_id = :'gava';
select lives_ok(format($$select interno.habilitar_beta_abacatepay(%L, true, 'convite beta')$$, :'carlos'),
  'operadora de configuração habilita');
select throws_ok(format($$select interno.habilitar_beta_abacatepay(%L, true, '  ')$$, :'bruno'),
  'P0001', 'motivo_obrigatorio');
select is(public.no_beta_abacatepay(:'carlos'), false, 'habilitado, mas o interruptor global segue desligado');

select testes.f16_beta(true);
select is(interno.recurso_ligado(null, 'abacatepay_beta'), true, 'flag ligada pela configuração (dois operadores)');
select is(public.no_beta_abacatepay(:'carlos'), true, 'flag + perfil habilitado');
select is(public.no_beta_abacatepay(:'bruno'), false, 'perfil não habilitado fica fora');

select interno.habilitar_beta_abacatepay(:'carlos', false, 'fim do teste');
select is(public.no_beta_abacatepay(:'carlos'), false, 'revogado sai do beta');
select is((select count(*) from public.auditoria_equipe where acao = 'beta_abacatepay_alterado')::int, 2,
  'habilitar e revogar ficam na auditoria da equipe');

-- Modelo do Passe: tabelas com RLS, sem escrita pelo cliente, seed passe-2026 v1.
select is((select preco_ct from public.plano where codigo = 'passe-2026' and versao = 1), 990::bigint, 'plano do seed');
select ok((select relrowsecurity from pg_class where oid = 'public.compra'::regclass), 'compra com RLS');
select ok(not has_table_privilege('authenticated', 'public.compra', 'INSERT'), 'cliente não grava compra');

-- Passe desligado não bloqueia criar_bolao.
select testes.entrar_como(:'carlos');
select lives_ok(format($$select public.criar_bolao('Bolão da Firma', %L, 'floresta', 'f16-beta-k1')$$, :'concurso_teste'),
  'Passe desligado não bloqueia criar_bolao');
select testes.sair();

select * from finish();
rollback;
