begin;
set local cota.ambiente = 'teste';
\ir _apoio/F13_cenarios.psql
select plan(13);

update public.bolao set registro_nao_declarado_em = '2026-12-31 17:00:00-03' where id = :'bolao2';
select testes.dar_papel(:'bolao2', :'participante', 'participante') as papel_f13 \gset
select testes.bolao_rateavel(3) as premiado, testes.bolao_rateavel(3, false) as sem_premio \gset
select organizador_id as org_premiado from public.bolao where id = :'premiado' \gset
select organizador_id as org_sem_premio from public.bolao where id = :'sem_premio' \gset
update public.resultado_aplicacao set aplicado_em = '2026-12-31 21:00:00-03'
where bolao_id in (:'premiado', :'sem_premio');

select testes.entrar_anonimo();
select throws_ok(format('select public.ler_transparencia(%L)', :'bolao2'), 'P0001', 'sem_permissao', 'anonimo recusado');
select testes.entrar_como(:'estranho');
select throws_ok(format('select public.ler_transparencia(%L)', :'bolao2'), 'P0001', 'sem_permissao', 'nao membro recusado');
select testes.entrar_como(:'participante');
select is(public.ler_transparencia(:'bolao2') #>> '{alertas,registro_nao_declarado}', 'true', 'alerta visivel');
select ok(public.ler_transparencia(:'bolao2')::text !~ '\+55', 'sem telefone');
select is(jsonb_array_length(public.ler_transparencia(:'bolao2')->'fotos'), 1, 'galeria realmente tem uma foto');
select is(public.ler_transparencia(:'bolao2') #>> '{fotos,0,redigido}', 'true', 'participante ve foto redigida');
select is(public.ler_transparencia(:'bolao2') #>> '{fotos,0,origem_captura}', 'camera', 'origem da captura');
select testes.entrar_como(:'coorganizador');
select is(public.ler_transparencia(:'bolao2') #>> '{fotos,0,redigido}', 'true', 'coorganizador ve foto redigida');
select is((select count(*) from storage.objects where bucket_id = 'bilhetes-originais'), 0::bigint, 'original inacessivel via Storage');
select testes.entrar_como(:'organizador');
select is(public.ler_transparencia(:'bolao2') #>> '{fotos,0,redigido}', 'false', 'organizador ve original');
select ok(jsonb_path_exists(public.ler_transparencia(:'bolao2'), '$.linha_do_tempo[*] ? (@.marco == "lista_selada")'), 'marco do selo');
select set_config('cota.agora', '2027-01-06 21:00:00-03', true) as agora \gset
select testes.entrar_como(:'org_premiado');
select is(public.ler_transparencia(:'premiado') #>> '{alertas,rateio_atrasado}', 'true', 'premiado sem rateio no prazo');
select testes.entrar_como(:'org_sem_premio');
select is(public.ler_transparencia(:'sem_premio') #>> '{alertas,rateio_atrasado}', 'false', 'sem premio nao tem rateio atrasado');
select * from finish();
rollback;
