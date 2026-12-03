-- F09 (revisão): depois de concluir_registro a partição dos jogos está fechada (registrado/corrigido
-- ou nao_registrado com devolução calculada). A correção com prova (D-14.1) troca as dezenas de um
-- jogo registrado, mas não pode desfazer um jogo registrado (ficaria fora do prêmio e sem devolução)
-- nem transformar em registrado um jogo declarado não registrado (que já teve a devolução gravada).
begin;
\ir _apoio/F09_cenarios.psql
select plan(7);

select pg_temp.bolao_montado(8, 2) as bolao \gset
select pg_temp.marcar_direto(:'bolao', 1, 7);
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select pg_temp.jogo_da_ordem(:'bolao', 1) as jogo1, pg_temp.jogo_da_ordem(:'bolao', 8) as jogo8,
       gen_random_uuid() as prova \gset
-- A prova é um arquivo de evidência do próprio bolão (FK e trava da F10).
insert into public.arquivo (id, bolao_id, categoria, bucket, storage_key, mime, bytes, hash, criado_em, enviado_por)
values (:'prova', :'bolao', 'prova_registro', 'bilhetes-originais', :'bolao' || '/' || :'prova' || '.jpg',
        'image/jpeg', 1024, decode(repeat('cc', 32), 'hex'), now(), :'organizador');

set local cota.agora = '2026-12-31 15:00-03';
select testes.entrar_como(:'organizador');
select is(public.concluir_registro(:'bolao', 4200, array[:'jogo8']::uuid[], 'Lotérica fechou', 'concluir-ac-01')->>'estado',
  'registrado', 'conclusão com o jogo 8 declarado');

set local cota.agora = '2026-12-31 19:00-03';
select throws_ok(format('select public.corrigir_registro_jogo(%L, null, %L, %L, %L)', :'jogo1', 'Desfazer', :'prova', 'corrigir-ac-01'),
  'P0001', 'estado_invalido', 'depois de concluir, desfazer um jogo registrado é recusado');
select throws_ok(format('select public.corrigir_registro_jogo(%L, %L, %L, %L, %L)', :'jogo8', '{1,2,3,4,5,6}', 'Achei o bilhete', :'prova', 'corrigir-ac-02'),
  'P0001', 'estado_invalido', 'jogo declarado não registrado não vira registrado depois da devolução');
select throws_ok(format('select public.corrigir_registro_jogo(%L, null, %L, %L, %L)', :'jogo8', 'Desfazer', :'prova', 'corrigir-ac-03'),
  'P0001', 'estado_invalido', 'jogo declarado não registrado também não é desfeito');
select is(public.corrigir_registro_jogo(:'jogo1', '{1,2,3,4,5,6}', 'Bilhete diferente', :'prova', 'corrigir-ac-04')->>'status',
  'corrigido', 'correção com prova de jogo registrado continua valendo');
select testes.sair();

select is((select array_agg(status order by j.ordem) from interno.registro_vigente r join public.jogo j on j.id = r.jogo_id
            join public.lista_jogos l on l.id = j.lista_id where l.bolao_id = :'bolao'),
  array['corrigido','registrado','registrado','registrado','registrado','registrado','registrado','nao_registrado'],
  'partição continua fechada');
select is((select count(*) from public.ajuste_cota where bolao_id = :'bolao' and tipo = 'devolucao_jogo_nao_registrado'),
  2::bigint, 'devoluções do jogo 8 intactas');

select * from finish();
rollback;
