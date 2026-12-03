-- F03.5: listar_meus_boloes por papel e urgência (unitário).
begin;
select plan(7);
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
select testes.criar_bolao(:'bruno', 'aberto', 'Bolão do Bruno') as x \gset
select testes.criar_bolao(:'carlos', 'fechado', 'Bolão da Firma 2026') as y \gset
select testes.criar_bolao(:'carlos', 'encerrado', 'Bolão Antigo') as z \gset
select testes.criar_bolao(:'carlos', 'rascunho', 'Rascunho do Carlos') as r \gset
select testes.dar_papel(:'y', :'bruno', 'participante');
select testes.dar_papel(:'z', :'bruno', 'participante');
select testes.dar_papel(:'r', :'bruno', 'participante');
select testes.entrar_como(:'bruno');
select is(jsonb_array_length(public.listar_meus_boloes()->'itens'), 3, 'não vê rascunho de outro organizador');
select is((select i->>'papel' from jsonb_array_elements(public.listar_meus_boloes()->'itens') i where i->>'bolao_id' = :'x'), 'organizador');
select is((select i->>'papel' from jsonb_array_elements(public.listar_meus_boloes()->'itens') i where i->>'bolao_id' = :'y'), 'participante');
select is(public.listar_meus_boloes()->'itens'->2->>'bolao_id', :'z', 'encerrado por último');
select is(public.listar_meus_boloes()->'itens'->0->>'concurso_nome', 'Mega da Virada 2026');
select is(jsonb_array_length(public.listar_meus_boloes(null, 1)->'itens'), 1, 'respeita p_limite');
select is(public.listar_meus_boloes()->>'proximo_cursor', null, 'cursor fica para a F04.7');
select testes.sair();
select * from finish();
rollback;
