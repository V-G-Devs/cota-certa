-- F15.1 (unitário): auditoria_equipe encadeada e append-only, concessão/revogação de papéis da equipe,
-- caminhos do operador e conflito de interesse. O caminho SQL com login próprio (session_user = eq_*)
-- está em supabase/tests/sessao/F15_equipe_login.sh: no Supabase o `postgres` não é superusuário e não
-- pode `set session authorization` (mesmo Ruling da F02.7).
begin;
\ir _apoio/F15_cenarios.psql
select plan(49);

-- ===== estrutura =====
select has_table('public', 'auditoria_equipe', 'auditoria_equipe existe');
select col_is_pk('public', 'auditoria_equipe', 'seq', 'seq é a chave');
select ok((select relrowsecurity from pg_class where oid = 'public.auditoria_equipe'::regclass), 'auditoria_equipe com RLS');
select is((select count(*) from pg_policies where schemaname = 'public' and tablename = 'auditoria_equipe')::int, 0, 'sem política: fechada ao cliente');
select has_function('public', 'operador_sql', array['text']);
select has_function('interno', 'registrar_auditoria_equipe', array['uuid','text','text','text','uuid','text','text']);
select has_function('interno', 'conceder_papel_equipe', array['uuid','text[]','text','text']);
select has_function('interno', 'revogar_papel_equipe', array['uuid','text','text']);
select has_function('interno', 'exigir_sem_conflito', array['uuid','uuid']);
select has_function('interno', 'primeira_quebra_auditoria_equipe', array[]::text[]);

-- ===== bootstrap (nenhum papel auditoria vigente; chamada pelo dono) =====
select interno.conceder_papel_equipe(:'bia', array['triagem'], 'eq_bia', 'bootstrap: triagem');
select is((select count(*) from public.equipe_papel where perfil_id = :'bia' and ativo)::int, 1, 'bootstrap sem auditoria ainda: concede triagem');
select interno.revogar_papel_equipe(:'bia', 'triagem', 'bootstrap: teste de revogação');
select is((select ativo::text || '/' || (revogado_em is not null)::text from public.equipe_papel where perfil_id = :'bia' and papel = 'triagem'),
  'false/true', 'revogar marca ativo = false e revogado_em');
select is((select count(*) from public.equipe_papel where perfil_id = :'bia')::int, 1, 'revogar nunca apaga a linha');
select is((select acao from public.auditoria_equipe order by seq desc limit 1), 'papel_equipe_revogado', 'revogação auditada');
select interno.conceder_papel_equipe(:'gava', array['auditoria','triagem','moderacao'], 'eq_gava', 'bootstrap');
select is((select count(*) from public.equipe_papel where perfil_id = :'gava' and ativo and revogado_em is null), 3::bigint, 'bootstrap concede 3 papéis');
select is((select db_role from public.equipe_papel where perfil_id = :'gava' and papel = 'moderacao'), 'eq_gava', 'login gravado no papel');
select is((select acao from public.auditoria_equipe order by seq desc limit 1), 'papel_equipe_concedido', 'concessão auditada');
select is((select count(*) from public.auditoria_equipe where acao = 'papel_equipe_concedido' and alvo_ref = :'gava')::int, 3, 'uma linha de auditoria por papel');
select ok((select operador_id is null from public.auditoria_equipe order by seq desc limit 1), 'bootstrap: operador nulo');
select is((select papel || '|' || escopo || '|' || resultado || '|' || motivo from public.auditoria_equipe order by seq desc limit 1),
  'dono|equipe:moderacao|ok|bootstrap', 'bootstrap: papel dono, escopo e motivo');
-- depois do bootstrap, o dono não concede nem revoga mais: só operador com papel auditoria pelo próprio login
select throws_ok(format($$ select interno.conceder_papel_equipe(%L, array['suporte'], null, 'x') $$, :'zeca'), 'P0001', 'sem_permissao', 'fim do bootstrap: dono não concede');
select throws_ok(format($$ select interno.revogar_papel_equipe(%L, 'triagem', 'x') $$, :'gava'), 'P0001', 'sem_permissao', 'fim do bootstrap: dono não revoga');

-- ===== validações (antes do bootstrap, numa transação à parte) =====
savepoint antes_validacoes;
update public.equipe_papel set ativo = false, revogado_em = now() where papel = 'auditoria';
select throws_ok(format($$ select interno.conceder_papel_equipe(%L, array['dono'], null, 'x') $$, :'zeca'), 'P0001', 'papel_invalido', 'papel fora da lista');
select throws_ok(format($$ select interno.conceder_papel_equipe(%L, array[]::text[], null, 'x') $$, :'zeca'), 'P0001', 'papel_invalido', 'lista vazia');
select throws_ok(format($$ select interno.conceder_papel_equipe(%L, array['suporte'], null, ' ') $$, :'zeca'), 'P0001', 'motivo_obrigatorio', 'motivo obrigatório');
select throws_ok($$ select interno.conceder_papel_equipe(gen_random_uuid(), array['suporte'], null, 'x') $$, 'P0001', 'perfil_inexistente', 'perfil precisa existir');
select throws_ok(format($$ select interno.conceder_papel_equipe(%L, array['suporte'], 'authenticated', 'x') $$, :'zeca'), 'P0001', 'login_equipe_invalido', 'login fora de cota_equipe');
select throws_ok(format($$ select interno.conceder_papel_equipe(%L, array['suporte'], 'eq_nao_existe', 'x') $$, :'zeca'), 'P0001', 'login_equipe_invalido', 'login inexistente');
select throws_ok(format($$ select interno.revogar_papel_equipe(%L, 'suporte', 'x') $$, :'zeca'), 'P0001', 'papel_equipe_inexistente', 'revogar papel que não está vigente');
select lives_ok(format($$ select interno.conceder_papel_equipe(%L, array['suporte'], null, 'painel sem login SQL') $$, :'zeca'), 'login SQL opcional (só painel)');
select lives_ok(format($$ select interno.conceder_papel_equipe(%L, array['suporte'], null, 'de novo') $$, :'zeca'), 'conceder papel já vigente não falha');
select is((select count(*) from public.equipe_papel where perfil_id = :'zeca' and papel = 'suporte')::int, 1, 'papel já vigente não duplica');
rollback to savepoint antes_validacoes;

-- ===== caminho SQL na sessão do teste (session_user = postgres, que não é equipe) =====
select throws_ok($$ select public.operador_sql('moderacao') $$, 'P0001', 'sem_permissao', 'operador_sql sem login de equipe');
-- ===== caminho painel (F02) =====
select lives_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'triagem') $$, :'gava'), 'painel: operador com triagem');
select throws_ok(format($$ select interno.exigir_papel_equipe(%L::uuid, 'triagem') $$, :'zeca'), 'P0001', 'sem_permissao', 'painel: sem papel');

-- ===== conflito de interesse =====
select testes.dar_papel(:'b', :'zeca', 'coorganizador');
select throws_ok(format($$ select interno.exigir_sem_conflito(%L, %L) $$, :'carlos', :'b'), 'P0001', 'conflito_interesse', 'organizador do bolão');
select throws_ok(format($$ select interno.exigir_sem_conflito(%L, %L) $$, :'zeca', :'b'), 'P0001', 'conflito_interesse', 'co-organizador do bolão');
select throws_ok(format($$ select interno.exigir_sem_conflito(%L, %L) $$, :'bruno', :'b'), 'P0001', 'conflito_interesse', 'participante do bolão');
select lives_ok(format($$ select interno.exigir_sem_conflito(%L, %L) $$, :'gava', :'b'), 'operador sem vínculo com o bolão');
select testes.dar_papel(:'b', :'bruno', 'participante', false);
select lives_ok(format($$ select interno.exigir_sem_conflito(%L, %L) $$, :'bruno', :'b'), 'papel inativo não gera conflito');

-- ===== append-only e cadeia =====
select throws_ok($$ update public.auditoria_equipe set motivo = 'x' $$, 'P0001', 'auditoria_imutavel', 'auditoria_equipe não aceita update');
select throws_ok($$ delete from public.auditoria_equipe $$, 'P0001', 'auditoria_imutavel', 'auditoria_equipe não aceita delete');
select throws_ok($$ truncate public.auditoria_equipe $$, 'P0001', 'auditoria_imutavel', 'auditoria_equipe não aceita truncate');
select ok((select bool_and(a.hash_anterior = b.hash) from public.auditoria_equipe a join public.auditoria_equipe b on b.seq = a.seq - 1), 'cadeia encadeada');
select is((select hash_anterior from public.auditoria_equipe order by seq limit 1), decode(repeat('00', 32), 'hex'), 'primeiro elo com anterior zero');
select is(interno.primeira_quebra_auditoria_equipe(), null::bigint, 'cadeia íntegra pelo verificador');
select interno.registrar_auditoria_equipe(:'gava', 'moderacao', 'teste_hash', 'bolao', :'b', 'conferir fórmula', 'ok') as seq_h \gset
select is((select hash from public.auditoria_equipe where seq = :seq_h),
  extensions.digest((select hash_anterior from public.auditoria_equipe where seq = :seq_h) || convert_to(interno.jcs(jsonb_build_object(
    'acao', 'teste_hash', 'alvo_ref', :'b', 'escopo', 'bolao', 'motivo', 'conferir fórmula', 'ocorrido_em',
    (select to_char(ocorrido_em at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') from public.auditoria_equipe where seq = :seq_h),
    'operador_id', :'gava', 'papel', 'moderacao', 'resultado', 'ok', 'seq', :seq_h, 'v', 'auditoria-equipe-v1')), 'UTF8'), 'sha256'),
  'hash = sha256(anterior || jcs(linha sem hash))');
savepoint adulterar;
alter table public.auditoria_equipe disable trigger user;
update public.auditoria_equipe set motivo = 'adulterado' where seq = 2;
select is(interno.primeira_quebra_auditoria_equipe(), 2::bigint, 'verificador aponta a linha adulterada');
rollback to savepoint adulterar;
select throws_ok($$ select interno.registrar_auditoria_equipe(null, 'moderacao', 'Acao Ruim', 'x', null, null, 'ok') $$, '23514', null, 'ação em snake_case');
select * from finish();
rollback;
