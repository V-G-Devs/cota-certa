-- F03.5 (integração): ordem completa, papel por prioridade, papel inativo, chaves e papéis reais.
begin;
select plan(11);
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
select testes.criar_usuario('+5569999990003', 'Estranho') as estranho \gset
-- ativos com fechamentos diferentes
select testes.criar_bolao(:'carlos', 'aberto', 'Fecha depois') as tarde \gset
select testes.criar_bolao(:'carlos', 'montado', 'Fecha antes') as cedo \gset
update public.bolao set fecha_em = fecha_em - interval '1 day' where id = :'cedo';
-- rascunhos do próprio Carlos (o mais recente primeiro)
select testes.criar_bolao(:'carlos', 'rascunho', 'Rascunho velho') as r1 \gset
select testes.criar_bolao(:'carlos', 'rascunho', 'Rascunho novo') as r2 \gset
alter table public.bolao disable trigger bolao_atualizado_em;   -- desfeito no rollback
update public.bolao set atualizado_em = now() - interval '2 days' where id = :'r1';
alter table public.bolao enable trigger bolao_atualizado_em;
-- cancelado onde é co-organizador; bolão de outro onde o papel está inativo
select testes.criar_bolao(:'bruno', 'cancelado', 'Cancelado') as canc \gset
select testes.dar_papel(:'canc', :'carlos', 'coorganizador');
select testes.criar_bolao(:'bruno', 'aberto', 'Saiu do bolão') as saiu \gset
select testes.dar_papel(:'saiu', :'carlos', 'participante', false);
-- dois papéis no mesmo bolão: organizador vence
select testes.dar_papel(:'tarde', :'carlos', 'participante');
select testes.entrar_como(:'carlos');
select is((select array_agg(i->>'nome' order by o) from jsonb_array_elements(public.listar_meus_boloes()->'itens') with ordinality t(i, o)),
  array['Fecha antes', 'Fecha depois', 'Rascunho novo', 'Rascunho velho', 'Cancelado'], 'ativos por fecha_em, rascunhos recentes, finalizados');
select is((select i->>'papel' from jsonb_array_elements(public.listar_meus_boloes()->'itens') i where i->>'bolao_id' = :'tarde'), 'organizador', 'organizador vence participante');
select is((select i->>'papel' from jsonb_array_elements(public.listar_meus_boloes()->'itens') i where i->>'bolao_id' = :'canc'), 'coorganizador');
select is((select count(*) from jsonb_array_elements(public.listar_meus_boloes()->'itens') i where i->>'bolao_id' = :'saiu')::int, 0, 'papel inativo não aparece');
select is((select array_agg(k order by k) from jsonb_object_keys(public.listar_meus_boloes()->'itens'->0) k),
  array['atualizado_em','bolao_id','concurso_nome','contagens','cor','estado','fecha_em','nome','papel','passo_rascunho','sorteio_previsto_em','total_cotas'],
  'chaves do item');
select ok(public.listar_meus_boloes()->'itens'->0->'contagens' ?& array['livres','reservadas','pagas','total_pago_ct'], 'contagens preenchidas desde a F04.7');
select is((public.listar_meus_boloes()->'itens'->0->>'sorteio_previsto_em')::timestamptz, '2026-12-31 20:00-03'::timestamptz, 'data do sorteio do concurso');
select testes.entrar_como(:'estranho');
select is(public.listar_meus_boloes()->'itens', '[]'::jsonb, 'sem bolões → lista vazia');
select is(jsonb_array_length(public.listar_meus_boloes(null, 0)->'itens'), 0, 'limite 0 → vazio');
select testes.entrar_anonimo();
select throws_ok($$ select public.listar_meus_boloes() $$, '42501', null, 'anon não lista');
select testes.sair();
select ok(not has_function_privilege('anon', 'public.listar_meus_boloes(text,integer)', 'EXECUTE'), 'sem EXECUTE para anon');
select * from finish();
rollback;
