-- F10 (revisão): registro_jogo.prova_arquivo_id aponta para um arquivo de evidência do MESMO bolão.
-- Prova inexistente ou de outro bolão vira erro de domínio (campo_invalido), não 23503 cru.
begin;
\ir _apoio/F09_cenarios.psql
select plan(3);

select pg_temp.bolao_montado(8, 2) as bolao \gset
select pg_temp.marcar_direto(:'bolao', 1, 8);
update public.bolao set estado = 'registrado' where id = :'bolao';
select pg_temp.bolao_montado(8, 2) as bolao_outro \gset
select perfil_id as org from public.bolao_papel where bolao_id = :'bolao' and papel = 'organizador' \gset
select perfil_id as org_outro from public.bolao_papel where bolao_id = :'bolao_outro' and papel = 'organizador' \gset
select pg_temp.jogo_da_ordem(:'bolao', 1) as jogo1,
       gen_random_uuid() as prova_propria, gen_random_uuid() as prova_alheia \gset

insert into public.arquivo (id, bolao_id, categoria, bucket, storage_key, mime, bytes, hash, criado_em, enviado_por)
values
  (:'prova_propria', :'bolao', 'prova_registro', 'bilhetes-originais', :'bolao' || '/' || :'prova_propria' || '.jpg',
   'image/jpeg', 1024, decode(repeat('cc', 32), 'hex'), now(), :'org'),
  (:'prova_alheia', :'bolao_outro', 'prova_registro', 'bilhetes-originais', :'bolao_outro' || '/' || :'prova_alheia' || '.jpg',
   'image/jpeg', 1024, decode(repeat('dd', 32), 'hex'), now(), :'org_outro');

set local cota.agora = '2026-12-31 15:00-03';
select testes.entrar_como(:'org');
select throws_ok(format('select public.corrigir_registro_jogo(%L, %L, %L, %L, %L)', :'jogo1', '{1,2,3,4,5,6}', 'Bilhete diferente', gen_random_uuid(), 'prova-f10-01'),
  'P0001', 'campo_invalido', 'prova inexistente é recusada com erro de domínio');
select throws_ok(format('select public.corrigir_registro_jogo(%L, %L, %L, %L, %L)', :'jogo1', '{1,2,3,4,5,6}', 'Bilhete diferente', :'prova_alheia', 'prova-f10-02'),
  'P0001', 'campo_invalido', 'prova de outro bolão é recusada');
select is(public.corrigir_registro_jogo(:'jogo1', '{1,2,3,4,5,6}', 'Bilhete diferente', :'prova_propria', 'prova-f10-03')->>'status',
  'corrigido', 'prova do próprio bolão vale');

select * from finish();
rollback;
