-- F10.2: autorizar_evidencia, classificar_recebimento e registrar_bilhete (horário do servidor,
-- classificação, deduplicação por hash, substituição, rejeição de jogo não registrado e aviso F14.1).
begin;
set local cota.ambiente = 'teste';
\ir _apoio/F10_cenarios.psql
select plan(13);

set local cota.agora = '2026-12-31 16:59:59-03'; -- limite_registro dos cenários: 17:00
select interno.registrar_bilhete(:'bolao', :'coorganizador', :'orig', :'red', :'h1', array[:'jogo1', :'jogo2']::uuid[], 'galeria', null) as res1 \gset

select is(:'res1'::jsonb->>'classificacao', 'no_prazo', 'co-organizador envia no prazo (D-13.7)');
select is((select origem_captura from public.bilhete where hash_original = :'h1'), 'galeria', 'origem marcada (D-13.8)');
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'foto_publicada'), 1::bigint, 'evento encadeado');
select is(
  (select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'fotos_publicadas'),
  (select count(*) from public.bolao_papel where bolao_id = :'bolao' and papel = 'participante' and ativo),
  'aviso aos membros pela F14.1');

select is(
  interno.registrar_bilhete(:'bolao', :'organizador', :'orig', :'red', :'h1', array[:'jogo1']::uuid[], null, null)->>'duplicado',
  'true', 'test_mesmo_hash_mesmo_bolao_devolve_existente');

-- Substituição gera foto_substituida mantendo o bilhete anterior.
select jsonb_build_object(
         'arquivo_id', gen_random_uuid(),
         'bucket', 'bilhetes-originais',
         'storage_key', :'bolao' || '/' || gen_random_uuid() || '.jpg',
         'mime', 'image/jpeg',
         'bytes', 111111,
         'hash_hex', '2222222222222222222222222222222222222222222222222222222222222222'
       ) as orig2,
       jsonb_build_object(
         'arquivo_id', gen_random_uuid(),
         'bucket', 'bilhetes-publicos',
         'storage_key', :'bolao' || '/' || gen_random_uuid() || '.jpg',
         'mime', 'image/jpeg',
         'bytes', 88888,
         'hash_hex', '6666666666666666666666666666666666666666666666666666666666666666'
       ) as red2 \gset
select interno.registrar_bilhete(:'bolao', :'organizador', :'orig2', :'red2', :'h2', array[:'jogo1']::uuid[], 'camera', (:'res1'::jsonb->>'bilhete_id')::uuid) as res_sub \gset
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'foto_substituida'), 1::bigint, 'substituição registra evento foto_substituida');
select is((select substitui_id::text from public.bilhete where id = (:'res_sub'::jsonb->>'bilhete_id')::uuid), :'res1'::jsonb->>'bilhete_id', 'bilhete novo aponta para o substituído');

set local cota.agora = '2026-12-31 17:00:01-03';
select is(interno.classificar_recebimento(:'bolao', interno.agora()), 'apos_limite', 'amarelo depois do limite_registro (L-39)');

set local cota.agora = '2026-12-31 20:00:00-03'; -- sorteio previsto dos cenários
select is(interno.classificar_recebimento(:'bolao', interno.agora()), 'apos_sorteio', 'vermelho a partir do sorteio');

select throws_ok(
  format($$ select interno.registrar_bilhete(%L, %L, %L, %L, %L, array[%L]::uuid[], null, null) $$,
         :'bolao', :'participante', :'orig', :'red', :'h3', :'jogo1'),
  'P0001', 'sem_permissao', 'participante não envia');

select throws_ok(
  format($$ select interno.registrar_bilhete(%L, %L, %L, %L, %L, array[%L]::uuid[], null, null) $$,
         :'bolao', :'organizador', :'orig', :'red', :'h3', :'jogo_de_outro_bolao'),
  'P0001', 'jogo_fora_da_lista', 'jogo de outro bolão');

-- Review Focus 4: jogo declarado nao_registrado é recusado.
select pg_temp.jogo_da_ordem(:'bolao', 3) as jogo3 \gset
insert into public.registro_jogo (jogo_id, versao, status, declarado_em, motivo, ator_id)
values (:'jogo3', 1, 'nao_registrado', '2026-12-31 16:00:00-03', 'Fila encerrou', :'organizador');

select throws_ok(
  format($$ select interno.registrar_bilhete(%L, %L, %L, %L, %L, array[%L]::uuid[], null, null) $$,
         :'bolao', :'organizador', :'orig', :'red', :'h3', :'jogo3'),
  'P0001', 'jogo_fora_da_lista', 'Review Focus 4: jogo declarado nao_registrado é recusado');

select throws_ok(
  format($$ select interno.registrar_bilhete(%L, %L, %L, %L, %L, array[%L]::uuid[], null, null) $$,
         :'bolao_fechado', :'organizador', :'orig', :'red', :'h4', :'jogo1'),
  'P0001', 'lista_nao_selada', 'antes do selo');

select * from finish();
rollback;
