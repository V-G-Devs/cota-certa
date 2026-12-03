-- F10.1: tabelas de evidência, imutabilidade, unicidade por (bolao_id, hash_original), FK de registro_jogo e RLS.
begin;
set local cota.ambiente = 'teste';
\ir _apoio/F10_cenarios.psql
select plan(12);

select has_table('public', 'arquivo', 'tabela arquivo existe');
select has_table('public', 'bilhete', 'tabela bilhete existe');
select has_table('public', 'bilhete_jogo', 'tabela bilhete_jogo existe');
select has_table('public', 'carimbo_tempo', 'tabela carimbo_tempo existe');

-- Insere um arquivo e um bilhete como dono para testar imutabilidade e unicidade.
select gen_random_uuid() as a1, gen_random_uuid() as a2, gen_random_uuid() as b1 \gset
insert into public.arquivo (id, bolao_id, categoria, bucket, storage_key, mime, bytes, hash, criado_em, enviado_por)
values
  (:'a1', :'bolao', 'bilhete_original', 'bilhetes-originais', :'bolao' || '/' || :'a1' || '.jpg', 'image/jpeg', 12000, :'h1', now(), :'organizador'),
  (:'a2', :'bolao', 'bilhete_publico',  'bilhetes-publicos',  :'bolao' || '/' || :'a2' || '.jpg', 'image/jpeg', 9000,  :'h2', now(), :'organizador');

insert into public.bilhete (id, bolao_id, arquivo_original_id, arquivo_redigido_id, hash_original, recebido_em, classificacao, origem_captura, enviado_por, evento_seq)
values (:'b1', :'bolao', :'a1', :'a2', :'h1', '2026-12-31 11:00:00-03', 'no_prazo', 'camera', :'organizador', 1);

insert into public.bilhete_jogo (bilhete_id, jogo_id, registro_versao)
values (:'b1', :'jogo1', null);

select throws_ok(
  $$ update public.bilhete set recebido_em = now() $$,
  'P0001', 'item_selado_imutavel', 'bilhete não altera recebido_em');

select throws_ok(
  $$ delete from public.bilhete $$,
  'P0001', 'item_selado_imutavel', 'bilhete não pode ser apagado');

select throws_ok(
  $$ update public.arquivo set bytes = 1 $$,
  'P0001', 'item_selado_imutavel', 'arquivo é imutável');

select throws_ok(
  $$ delete from public.bilhete_jogo $$,
  'P0001', 'item_selado_imutavel', 'bilhete_jogo é imutável');

select throws_ok(
  format($$ insert into public.bilhete (bolao_id, arquivo_original_id, arquivo_redigido_id, hash_original, recebido_em, classificacao, enviado_por, evento_seq)
            values (%L, %L, %L, %L, now(), 'no_prazo', %L, 2) $$,
         :'bolao', :'a1', :'a2', :'h1', :'organizador'),
  '23505', null, 'mesmo hash_original no mesmo bolão é recusado');

-- FK registro_jogo.prova_arquivo_id -> arquivo.id
select throws_ok(
  format($$ insert into public.registro_jogo (jogo_id, versao, status, declarado_em, prova_arquivo_id, ator_id)
            values (%L, 1, 'registrado', now(), %L, %L) $$,
         :'jogo2', gen_random_uuid(), :'organizador'),
  '23503', null, 'registro_jogo.prova_arquivo_id referencia arquivo.id');

-- RLS e sem escrita direta pelo cliente
select testes.entrar_como(:'participante');
select is(
  (select count(*) from public.arquivo where bolao_id = :'bolao' and categoria = 'bilhete_original'),
  0::bigint, 'participante não vê metadados do arquivo original');

select testes.entrar_como(:'organizador');
select throws_ok(
  format($$ insert into public.bilhete (bolao_id, arquivo_original_id, arquivo_redigido_id, hash_original, recebido_em, classificacao, enviado_por, evento_seq)
            values (%L, %L, %L, %L, now(), 'no_prazo', %L, 3) $$,
         :'bolao', :'a1', :'a2', :'h3', :'organizador'),
  '42501', null, 'organizador não faz insert direto em bilhete');

select * from finish();
rollback;
