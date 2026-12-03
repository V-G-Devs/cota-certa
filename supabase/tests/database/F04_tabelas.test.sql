-- F04.1: tabelas da fase, cifra pelo Vault, regras do bolão e pontos de extensão.
begin;
\ir _apoio/F04_cenarios.psql
select plan(30);
select has_table('public', 'combinado_versao', 'combinado_versao existe');
select ok(interno.regras_concurso(:'concurso_teste') @> '{"cota_min_ct":100,"total_cotas_max":100,"dezenas_max":15,"passe_ligado":false,"abacatepay_beta":false}',
          'limites iniciais e flags desligadas');
select has_table('public', 'convite', 'convite existe');
select has_table('public', 'chave_pix_historico', 'chave_pix_historico existe');
select has_table('public', 'grupo', 'grupo existe');
select has_table('public', 'grupo_membro', 'grupo_membro existe');
select is(interno.decifrar(interno.cifrar('52998224725')), '52998224725', 'cifra ida e volta');
select isnt(interno.cifrar('x'), interno.cifrar('x'), 'cifra com sal aleatório');
select ok(position('52998224725' in encode(interno.cifrar_chave_pix('52998224725'), 'escape')) = 0, 'cifrado não contém o texto claro');
select is((interno.regras_concurso(:'concurso_teste')->>'selo')::interval, interval '4 hours', 'selo = fechamento + 4 h');
select is((interno.regras_concurso(:'concurso_teste')->>'conciliacao')::interval, interval '2 hours', 'conciliação 2 h');
select is((interno.regras_concurso(:'concurso_teste')->>'rascunho_expira')::interval, interval '30 days', 'rascunho expira em 30 dias');
select is(interno.decifrar_chave_pix(interno.cifrar_chave_pix('+5511987654321')), '+5511987654321', 'cifra da chave Pix');
select throws_ok($$ select interno.decifrar(interno.cifrar_chave_pix('x')) $$, 'P0001', 'cifra_indisponivel', 'segredos diferentes não se misturam');
select is((interno.regras_concurso(:'concurso_teste')->>'fechamento_maximo')::timestamptz,
          '2099-12-30 20:00-03'::timestamptz, 'máximo 30/12 20:00');
select is((interno.regras_concurso(:'concurso_teste')->>'fechamento_padrao')::timestamptz,
          '2099-12-30 18:00-03'::timestamptz, 'padrão 30/12 18:00');
select results_eq($$ select (r->>'preco_base_ct')::int, (r->>'cota_padrao_ct')::int, (r->>'total_cotas_padrao')::int,
                            (r->>'max_por_pessoa_padrao')::int, (r->>'nome_min')::int, (r->>'nome_max')::int
                       from (select interno.regras_concurso((select id from public.concurso where modalidade = 'teste_f04')) r) x $$,
  $$ values (600, 2500, 40, 4, 3, 40) $$, 'padrões de criação (D-14.7)');
-- regras_bolao lê a configuração do bolão e as flags por recurso_ligado
select pg_temp.usuario('dono') as dono \gset
select testes.criar_bolao(:'dono') as bv \gset
select is((interno.regras_bolao(:'bv')->>'fechamento_padrao')::timestamptz, '2026-12-30 18:00-03'::timestamptz, 'regras_bolao pela config do bolão');
select is(interno.contagens_cotas(:'bv'), '{"livres":40,"reservadas":0,"pagas":0,"total_pago_ct":0,"em_oferta":0}'::jsonb, 'contagens: todas livres');
select is(interno.pendencias_painel(:'bv'), '[]'::jsonb, 'pendências vazias');
select lives_ok(format('select interno.apos_publicar(%L)', :'bv'), 'apos_publicar no-op');
-- checks dos valores do bolão
select throws_ok(format('update public.bolao set cor = %L where id = %L', 'roxo', :'bv'), '23514', null, 'cor fora da lista');
select throws_ok(format('update public.bolao set formato = %L where id = %L', 'gigante', :'bv'), '23514', null, 'formato fora da lista');
select throws_ok(format('update public.bolao set modo_pix = %L where id = %L', 'cartao', :'bv'), '23514', null, 'modo_pix fora da lista');
-- uma só chave corrente por bolão
insert into public.chave_pix_historico (bolao_id, versao, tipo, chave_cifrada, mascara, nome_recebedor, vigente_desde)
values (:'bv', 1, 'cpf', interno.cifrar_chave_pix('52998224725'), '***.982.247-**', 'Carlos A. Silva', now());
select throws_ok(format($$ insert into public.chave_pix_historico (bolao_id, versao, tipo, chave_cifrada, mascara, nome_recebedor, vigente_desde)
  values (%L, 2, 'cpf', '\x00', 'm', 'Carlos A. Silva', now()) $$, :'bv'), '23505', null, 'uma chave corrente por bolão');
-- cliente sem acesso
select testes.entrar_como(pg_temp.usuario('curioso'));
select throws_ok('select * from public.chave_pix_historico', '42501', null, 'cliente não lê chave');
select throws_ok('select interno.decifrar(null)', '42501', null, 'cliente não executa interno');
select throws_ok('select * from public.combinado_versao', '42501', null, 'cliente não lê combinado_versao direto');
select testes.entrar_anonimo();
select throws_ok('select * from public.convite', '42501', null, 'anon não lê convite');
select testes.entrar_servico();
select is(interno.decifrar(interno.cifrar('y')), 'y', 'service_role usa a cifra (Edges de serviço)');
select * from finish();
rollback;
