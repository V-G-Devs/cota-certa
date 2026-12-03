-- F10 integração: fluxo completo de evidência como papéis reais (service_role + authenticated),
-- cobertura de fotos, visibilidade do caminho original (só organizador/co-organizador) e cadeia de auditoria íntegra.
begin;
set local cota.ambiente = 'teste';
\ir _apoio/F10_cenarios.psql
select plan(10);

set local cota.agora = '2026-12-31 14:30:00-03';

-- 1. Co-organizador publica foto cobrindo jogos 1 e 2 via service_role.
select testes.entrar_servico();
select interno.registrar_bilhete(:'bolao', :'coorganizador', :'orig', :'red', :'h1', array[:'jogo1', :'jogo2']::uuid[], 'camera', null) as reg \gset
select testes.sair();

-- 2. Carimbo é gravado e vinculado ao bilhete.
select id as carimbo_id from public.carimbo_tempo where bolao_id = :'bolao' and seq = (:'reg'::jsonb->>'evento_seq')::bigint \gset
select testes.entrar_servico();
select interno.gravar_carimbo(:'carimbo_id', 'tsa-integracao', '\x308201'::bytea, '2026-12-31 14:31:00-03');
select testes.sair();

-- 3. Participante lê cobertura: vê 2/10 cobertos, caminho_publico, carimbo='carimbado', pode_enviar=false, pode_cobrar=true, e NÃO vê caminho_original.
select testes.entrar_como(:'participante_pago');
select public.ler_cobertura_fotos(:'bolao') as cob_part \gset
select is((:'cob_part'::jsonb->>'jogos_total')::int, 10, 'total de jogos na cobertura');
select is((:'cob_part'::jsonb->>'jogos_cobertos')::int, 2, '2 jogos cobertos');
select is((:'cob_part'::jsonb->>'pode_enviar')::boolean, false, 'participante não pode enviar');
select is((:'cob_part'::jsonb->>'pode_cobrar')::boolean, true, 'participante pago pode cobrar');
select is(:'cob_part'::jsonb->'fotos'->0->>'carimbo', 'carimbado', 'carimbo refletido na leitura');
select is(:'cob_part'::jsonb->'fotos'->0 ? 'caminho_original', false, 'participante não recebe caminho_original');

-- 4. Co-organizador lê cobertura: pode_enviar=true e recebe caminho_original.
select testes.entrar_como(:'coorganizador');
select public.ler_cobertura_fotos(:'bolao') as cob_coorg \gset
select is((:'cob_coorg'::jsonb->>'pode_enviar')::boolean, true, 'co-organizador pode enviar');
select is(:'cob_coorg'::jsonb->'fotos'->0 ? 'caminho_original', true, 'co-organizador recebe caminho_original');

-- 5. Estranho é barrado na cobertura.
select testes.entrar_como(:'estranho');
select throws_ok(
  format($$ select public.ler_cobertura_fotos(%L) $$, :'bolao'),
  'P0001', 'sem_permissao', 'estranho não lê cobertura');

-- 6. Cadeia de auditoria segue íntegra após fotos.
select testes.sair();
select is(interno.primeira_quebra_cadeia(:'bolao'), null::bigint, 'cadeia de auditoria íntegra');

select * from finish();
rollback;
