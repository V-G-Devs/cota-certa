-- F10.1: buckets privados bilhetes-originais e bilhetes-publicos e políticas por bolao_id.
begin;
set local cota.ambiente = 'teste';
\ir _apoio/F10_cenarios.psql
select plan(5);

-- objetos criados como service_role pelo cenário: <bolao>/a.jpg em cada bucket
select testes.entrar_como(:'participante');
select is((select count(*) from storage.objects where bucket_id = 'bilhetes-originais'), 0::bigint, 'participante não vê original');
select is((select count(*) from storage.objects where bucket_id = 'bilhetes-publicos'), 1::bigint, 'participante vê a versão borrada');

select testes.entrar_como(:'coorganizador');
select is((select count(*) from storage.objects where bucket_id = 'bilhetes-originais'), 0::bigint, 'co-organizador não vê original');

select testes.entrar_como(:'estranho');
select is((select count(*) from storage.objects where bucket_id = 'bilhetes-publicos'), 0::bigint, 'quem não é do bolão não vê');

select testes.entrar_como(:'organizador');
select throws_ok(
  format($$ insert into storage.objects(bucket_id, name) values ('bilhetes-originais', %L || '/x.jpg') $$, :'bolao'),
  '42501', null, 'sem insert direto');

select * from finish();
rollback;
