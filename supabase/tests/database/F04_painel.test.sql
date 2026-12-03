-- F04.7: listar_meus_boloes estendida (contagens, passo do rascunho, cursor), ler_painel e expiração
-- de rascunhos (Review Focus 3, D-14.1, D-14.3, L-18).
begin;
\ir _apoio/F04_cenarios.psql
select plan(29);
select pg_temp.usuario('org') as org \gset
select pg_temp.usuario('estranho') as estranho \gset
select pg_temp.usuario('coorg') as coorg \gset
select pg_temp.usuario('part') as part \gset
select testes.aceitar_documentos(:'org');
select testes.entrar_como(:'org');
select pg_temp.rascunho_valido(:'org') as aberto \gset
select public.publicar_bolao(:'aberto', 'publicar-painel');
select (public.criar_bolao('Rascunho da Família', :'concurso_teste', 'menta', 'chave-painel-k')->>'bolao_id') as rasc \gset
select pg_temp.rascunho_valido(:'org') as rasc_chave \gset
-- tudo na mesma transação tem o mesmo now(): o rascunho sem chave fica um dia mais velho
select testes.sair();
select pg_temp.envelhecer_rascunho(:'rasc', 1);
select testes.entrar_como(:'org');
select is(public.listar_meus_boloes()->'itens'->0->>'bolao_id', :'aberto', 'ativo antes do rascunho');
select is(jsonb_array_length(public.listar_meus_boloes()->'itens'), 3, 'três bolões');
-- rascunhos por atualizado_em decrescente: o com chave foi editado por último
select is(public.listar_meus_boloes()->'itens'->1->>'bolao_id', :'rasc_chave', 'rascunho editado por último vem antes');
select is(public.listar_meus_boloes()->'itens'->1->>'passo_rascunho', 'combinados', 'RF3: com chave reabre em B05');
select is(public.listar_meus_boloes()->'itens'->2->>'passo_rascunho', 'cotas', 'RF3: sem chave retoma em B02');
select is(public.listar_meus_boloes()->'itens'->0->'passo_rascunho', 'null'::jsonb, 'publicado sem passo');
select is(public.listar_meus_boloes()->'itens'->0->'contagens'->>'livres', '40', 'contagens na lista');
select is(public.listar_meus_boloes()->'itens'->0->>'concurso_nome', 'Concurso de teste F04', 'mesmas chaves da F03.5');
-- cursor: páginas de 1 item até acabar
select public.listar_meus_boloes(null, 1) as p1 \gset
select isnt(:'p1'::jsonb->>'proximo_cursor', null, 'há próxima página');
select public.listar_meus_boloes(:'p1'::jsonb->>'proximo_cursor', 1) as p2 \gset
select is(:'p2'::jsonb->'itens'->0->>'bolao_id', :'rasc_chave', 'segunda página traz o rascunho mais recente');
select public.listar_meus_boloes(:'p2'::jsonb->>'proximo_cursor', 1) as p3 \gset
select is(:'p3'::jsonb->'itens'->0->>'bolao_id', :'rasc', 'terceira página traz o outro rascunho');
select is(:'p3'::jsonb->>'proximo_cursor', null, 'última página sem cursor');
select is(public.listar_meus_boloes(null, 3)->>'proximo_cursor', null, 'página exata sem cursor');
select throws_ok($$ select public.listar_meus_boloes('lixo', 1) $$, 'P0001', 'cursor_invalido');
-- painel
select is(public.ler_painel(:'aberto')->'contagens'->>'livres', '40', 'contagens');
select is(public.ler_painel(:'aberto')->'etapas'->0->>'situacao', 'atual', 'etapa Aberto atual');
select is((select array_agg(e->>'chave' order by o) from jsonb_array_elements(public.ler_painel(:'aberto')->'etapas') with ordinality x(e, o)),
  array['aberto','fechamento','conciliacao','selo','registro','fotos','sorteio'], 'sete etapas fixas');
select is(public.ler_painel(:'aberto')->'bolao'->>'compromisso_hex',
  encode((select compromisso_semente from bolao where id = :'aberto'), 'hex'), 'compromisso no painel');
select ok(public.ler_painel(:'aberto')::text !~ '(telefone|phone|\+5569|chave_pix|52998224725)', 'D-14.3: sem telefone nem chave');
select is(public.ler_painel(:'aberto')->>'papel', 'organizador', 'papel organizador');
-- co-organizador lê o painel; participante não
select testes.sair();
select testes.dar_papel(:'aberto', :'coorg', 'coorganizador');
select testes.dar_papel(:'aberto', :'part', 'participante');
select testes.entrar_como(:'coorg');
select is(public.ler_painel(:'aberto')->>'papel', 'coorganizador', 'co-organizador lê o painel');
select testes.entrar_como(:'part');
select throws_ok(format('select public.ler_painel(%L)', :'aberto'), 'P0001', 'sem_permissao', 'participante não lê o painel');
-- a lista acompanha o ponto de extensão interno.contagens_cotas (trocado só nesta transação)
select testes.sair();
create or replace function interno.contagens_cotas(p_bolao_id uuid) returns jsonb
  language sql set search_path = '' as $$ select '{"livres":37,"reservadas":2,"pagas":1,"total_pago_ct":2500}'::jsonb $$;
select testes.entrar_como(:'org');
select is(public.listar_meus_boloes()->'itens'->0->'contagens'->>'pagas', '1', 'contagens vêm de interno.contagens_cotas');
select testes.entrar_como(:'estranho');
select is(jsonb_array_length(public.listar_meus_boloes()->'itens'), 0, 'estranho não vê');
select throws_ok(format('select public.ler_painel(%L)', :'aberto'), 'P0001', 'sem_permissao');
-- expiração: 31 dias expira, 29 não
select testes.sair();
select pg_temp.envelhecer_rascunho(:'rasc', 31);
select pg_temp.envelhecer_rascunho(:'rasc_chave', 29);
select testes.entrar_servico();
select is(interno.expirar_rascunhos(), 1, 'rascunho de 31 dias expira');
select testes.sair();
select results_eq(format('select estado, cancelado_motivo from bolao where id in (%L, %L) order by atualizado_em', :'rasc_chave', :'rasc'),
  $$ values ('rascunho'::text, null::text), ('cancelado', 'rascunho_expirado') $$, 'só o velho foi cancelado');
select ok(exists(select 1 from evento_auditoria where bolao_id = :'rasc' and tipo = 'bolao_cancelado'
  and dados_publicaveis = '{"motivo":"rascunho_expirado"}'), 'evento bolao_cancelado');
select ok(exists(select 1 from cron.job where jobname = 'expirar_rascunhos' and command = 'select interno.expirar_rascunhos()'), 'job diário sem segredo');
select * from finish();
rollback;
