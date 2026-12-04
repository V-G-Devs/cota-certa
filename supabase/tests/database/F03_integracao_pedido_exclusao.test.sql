-- F03.6 (integração): impedimentos por papel e estado, idempotência (Review Focus 4), consulta com
-- limite de tentativas, RLS do pedido, conta em exclusão e papéis reais.
begin;
\ir _apoio/F03_cenarios.psql
select plan(31);
select testes.criar_usuario('+5569999990001', 'Carlos A. Silva') as carlos \gset
select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
select testes.criar_usuario('+5569999990003', 'Estranho') as estranho \gset
select testes.criar_bolao(:'carlos', 'fechado', 'Bolão da Firma 2026') as b \gset
select testes.criar_bolao(:'carlos', 'encerrado', 'Bolão Antigo') as z \gset
select testes.criar_bolao(:'carlos', 'cancelado', 'Bolão Cancelado') as c \gset
select testes.criar_bolao(:'bruno', 'rascunho', 'Rascunho do Bruno') as r \gset
select testes.criar_bolao(:'estranho', 'aberto', 'Bolão do Estranho') as e \gset
select testes.dar_papel(:'b', :'bruno', 'participante');
select testes.dar_papel(:'z', :'bruno', 'participante');
select testes.dar_papel(:'c', :'bruno', 'participante');
select testes.dar_papel(:'e', :'bruno', 'coorganizador');
insert into public.participante (bolao_id, perfil_id, nome_curto, origem)
values (:'b', :'bruno', 'Bruno', 'app') returning id as participante_pago \gset
insert into public.cota (bolao_id, numero, titular_id, estado, valor_ct)
values (:'b', 1, :'participante_pago', 'paga', 2500);
select testes.aceitar_documentos(:'bruno');
-- A cota paga no bolão em andamento impede apenas a etapa ligada à obrigação.
select testes.entrar_como(:'bruno');
select is((select array_agg(i->>'bolao_nome') from jsonb_array_elements(public.consultar_impedimentos_exclusao()->'impedimentos') i),
  array['Bolão da Firma 2026'], 'rascunho, encerrado, cancelado e co-organização não impedem');
select is(public.consultar_impedimentos_exclusao()->'impedimentos'->0->>'motivo', 'participa_bolao_em_andamento');
select is(public.consultar_impedimentos_exclusao()->'apaga_agora', '["nome","nome_curto","telefone","sessoes","avisos"]'::jsonb);
select is(public.consultar_impedimentos_exclusao()->'retido', '["aceites_de_documentos","historico_dos_boloes"]'::jsonb);
select is(public.consultar_impedimentos_exclusao()->'pedido_ativo', 'null'::jsonb, 'sem pedido ativo');
-- pedido: duplo toque com a mesma chave não gera dois protocolos (Review Focus 4)
select public.solicitar_exclusao('EXCLUIR', 'chave-bruno-1') as p1 \gset
select public.solicitar_exclusao('EXCLUIR', 'chave-bruno-1') as p2 \gset
select is((:'p2'::jsonb)->>'protocolo', (:'p1'::jsonb)->>'protocolo', 'mesma chave → mesmo protocolo');
select is((:'p2'::jsonb)->>'recibo', null, 'recibo só na criação');
select ok(char_length((:'p1'::jsonb)->>'recibo') = 24 and (:'p1'::jsonb)->>'recibo' ~ '^[0-9A-HJKMNP-TV-Z]+$', 'recibo com 24 caracteres base32 Crockford');
select is((:'p1'::jsonb)->>'estado', 'solicitado');
select is(((:'p1'::jsonb)->>'prazo_em')::timestamptz, now() + interval '30 days', 'prazo = confirmação + 30 dias (L-65)');
select is(((:'p1'::jsonb)->>'liberacao_prevista')::timestamptz, '2027-03-31 20:00-03'::timestamptz, 'liberação prevista');
select testes.sair();
select is((select count(*) from public.pedido_privacidade where perfil_id = :'bruno')::int, 1, 'um só pedido');
select is((select status from public.perfil where id = :'bruno'), 'exclusao_solicitada', 'perfil em exclusão');
select ok((select recibo_hash = extensions.digest((:'p1'::jsonb)->>'recibo', 'sha256') from public.pedido_privacidade where perfil_id = :'bruno'), 'guarda só o hash do recibo');
select is((select count(*) from public.comando_idempotente where resultado::text like '%' || ((:'p1'::jsonb)->>'recibo') || '%')::int, 0, 'recibo nunca gravado em claro');
select throws_ok(format($$ select interno.exigir_conta_apta(%L) $$, :'bruno'), 'P0001', 'conta_em_exclusao', 'novos vínculos bloqueados');
select testes.entrar_como(:'bruno');
select is(public.ler_minha_conta()->'pedido_privacidade'->>'protocolo', (:'p1'::jsonb)->>'protocolo', 'ler_minha_conta mostra o pedido');
select is(public.consultar_impedimentos_exclusao()->'pedido_ativo'->>'protocolo', (:'p1'::jsonb)->>'protocolo', 'pedido ativo nos impedimentos');
select throws_ok($$ select public.atualizar_perfil('Bruno Lima', null, 1) $$, 'P0001', 'conta_em_exclusao');
-- RLS: vê o próprio pedido, sem o hash do recibo
select is((select count(*) from public.pedido_privacidade)::int, 1, 'vê o próprio pedido');
select throws_ok($$ select recibo_hash from public.pedido_privacidade $$, '42501', null, 'hash do recibo fora do alcance');
select testes.entrar_como(:'estranho');
select is((select count(*) from public.pedido_privacidade)::int, 0, 'não vê pedido alheio');
-- chave e reautenticação
select throws_ok($$ select public.solicitar_exclusao('EXCLUIR', 'curta') $$, 'P0001', 'chave_invalida');
select set_config('request.jwt.claims', (current_setting('request.jwt.claims')::jsonb - 'amr')::text, true);
select throws_ok($$ select public.solicitar_exclusao('EXCLUIR', 'chave-estranho-1') $$, 'P0001', 'reautenticacao_necessaria', 'sem amr → reautenticar');
-- consulta anônima: 5 recibos errados na hora travam o protocolo, mesmo com o recibo certo depois
select testes.entrar_anonimo();
select is(public.consultar_pedido_privacidade('PRV-0000-0000', 'x')->>'erro', 'pedido_nao_encontrado', 'protocolo inexistente');
select is(public.consultar_pedido_privacidade(lower((:'p1'::jsonb)->>'protocolo'), (:'p1'::jsonb)->>'recibo')->>'protocolo', (:'p1'::jsonb)->>'protocolo', 'protocolo em minúsculas também vale');
select is((select array_agg(k order by k) from jsonb_object_keys(public.consultar_pedido_privacidade((:'p1'::jsonb)->>'protocolo', (:'p1'::jsonb)->>'recibo')) k),
  array['concluido_em','confirmado_em','estado','liberacao_prevista','prazo_em','protocolo'], 'só dados do pedido, nada pessoal');
select is((select count(*) from (select public.consultar_pedido_privacidade((:'p1'::jsonb)->>'protocolo', 'errado-' || n) r
  from generate_series(1, 5) n) x where x.r->>'erro' = 'pedido_nao_encontrado')::int, 5, '5 recibos errados');
select is(public.consultar_pedido_privacidade((:'p1'::jsonb)->>'protocolo', (:'p1'::jsonb)->>'recibo')->>'erro', 'muitas_tentativas', '6ª tentativa na hora é barrada');
select testes.sair();
select is((select falhas_consulta from public.pedido_privacidade where perfil_id = :'bruno'), 5, 'falhas gravadas');
select testes.entrar_servico();
select throws_ok($$ select interno.impedimentos_exclusao(gen_random_uuid()) $$, '42501', null, 'interno fechado');
select testes.sair();
select * from finish();
rollback;
