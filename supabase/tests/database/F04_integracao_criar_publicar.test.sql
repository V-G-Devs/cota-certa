-- F04 (integração, papéis reais): organizador cria, edita, publica e vê o painel; co-organizador só lê;
-- outro usuário e anon não tocam em nada; tabelas da fase fechadas para clientes; nenhum dado pessoal
-- (CPF, nome do recebedor) na auditoria; repetição idempotente devolve o mesmo resultado.
begin;
\ir _apoio/F04_cenarios.psql
select plan(25);
select pg_temp.usuario('org') as org \gset
select pg_temp.usuario('coorg') as coorg \gset
select pg_temp.usuario('estranho') as estranho \gset
select auth_id as org_auth from perfil where id = :'org' \gset
select testes.aceitar_documentos(:'org');
select testes.aceitar_documentos(:'estranho');

-- organizador: criar (idempotente) e editar
select testes.entrar_como(:'org');
select public.criar_bolao('Bolão Integração', :'concurso_teste', 'menta', 'integracao-criar-1') as criado \gset
select (:'criado'::jsonb->>'bolao_id') as b \gset
select is(public.criar_bolao('Bolão Integração', :'concurso_teste', 'menta', 'integracao-criar-1'), :'criado'::jsonb,
  'mesma chave devolve o mesmo bolão');
select is((select count(*)::int from bolao_papel where perfil_id = :'org' and papel = 'organizador'), 1, 'um único bolão criado');
select lives_ok(format($$ select public.editar_rascunho(%L, '{"chave_pix_tipo":"cpf","chave_pix":"529.982.247-25","nome_recebedor":"Carlos A. Silva","cota_ct":1000,"total_cotas":30,"max_por_pessoa":3}') $$, :'b'),
  'organizador edita cotas e chave');
select is(public.ler_rascunho(:'b')->'chave_pix'->>'mascara', '***.982.247-**', 'projeção só com a máscara');
select ok(position('52998224725' in public.ler_rascunho(:'b')::text) = 0, 'chave em claro não sai na projeção');
-- tabelas da fase fechadas mesmo para o dono
select throws_ok('select * from public.chave_pix_historico', '42501', null, 'organizador não lê a tabela da chave');
select throws_ok('select * from public.combinado_versao', '42501', null, 'nem a dos combinados');
select throws_ok('select * from public.convite', '42501', null, 'nem a de convites');
select testes.sair();

-- co-organizador: vê o painel, não edita nem publica
select testes.dar_papel(:'b', :'coorg', 'coorganizador');
select testes.entrar_como(:'coorg');
select is(public.ler_painel(:'b')->>'papel', 'coorganizador', 'co-organizador lê o painel');
select throws_ok(format($$ select public.editar_rascunho(%L, '{"cota_ct":2000}') $$, :'b'), 'P0001', 'sem_permissao',
  'co-organizador não edita');
select throws_ok(format($$ select public.publicar_bolao(%L, 'coorg-publica-1') $$, :'b'), 'P0001', 'sem_permissao',
  'co-organizador não publica');
select throws_ok(format($$ select public.ler_rascunho(%L) $$, :'b'), 'P0001', 'sem_permissao', 'nem lê o rascunho');
select testes.sair();

-- estranho: nada
select testes.entrar_como(:'estranho');
select throws_ok(format($$ select public.ler_painel(%L) $$, :'b'), 'P0001', 'sem_permissao', 'estranho não vê o painel');
select throws_ok(format($$ select public.ler_rascunho(%L) $$, :'b'), 'P0001', 'sem_permissao', 'nem o rascunho');
select throws_ok(format($$ select public.publicar_bolao(%L, 'estranho-publica') $$, :'b'), 'P0001', 'sem_permissao',
  'nem publica');
select is(public.listar_meus_boloes()->'itens', '[]'::jsonb, 'bolão alheio não aparece na lista');
select testes.sair();

-- anon: sem EXECUTE
select testes.entrar_anonimo();
select throws_ok(format($$ select public.criar_bolao('X bolão', %L, 'ouro', 'anon-cria-123') $$, :'concurso_teste'), '42501',
  null, 'anon não cria');
select throws_ok(format($$ select public.ler_painel(%L) $$, :'b'), '42501', null, 'anon não lê painel');
select throws_ok('select public.listar_concursos_disponiveis()', '42501', null, 'anon não lista concursos');
select testes.sair();

-- publicar (idempotente) e conferir a auditoria
select testes.entrar_como(:'org');
select public.publicar_bolao(:'b', 'integracao-publicar-1') as pub \gset
select is(public.publicar_bolao(:'b', 'integracao-publicar-1'), :'pub'::jsonb, 'publicar repetido devolve o mesmo compromisso');
select is((public.listar_meus_boloes()->'itens'->0->>'estado'), 'aberto', 'lista mostra aberto');
select is((public.ler_painel(:'b')->'contagens'->>'livres')::int, 30, 'painel com 30 livres');
select testes.sair();
select ok(not exists (select 1 from evento_auditoria where bolao_id = :'b'
    and (dados_publicaveis::text ~ '529\.?982\.?247' or dados_publicaveis::text ilike '%carlos%')),
  'auditoria sem CPF nem nome do recebedor');
select is((select count(*)::int from evento_auditoria where bolao_id = :'b' and tipo = 'semente_comprometida'), 1,
  'um único compromisso da semente');
select is(interno.primeira_quebra_cadeia(:'b'), null, 'cadeia de hash válida');
select * from finish();
rollback;
