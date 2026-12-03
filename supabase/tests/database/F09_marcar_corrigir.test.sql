begin;
\ir _apoio/F09_cenarios.psql
select plan(20);

select pg_temp.bolao_montado(8, 2) as bolao \gset
select pg_temp.bolao_montado(8, 2) as bolao2 \gset
select pg_temp.marcar_direto(:'bolao2', 1, 8);
update public.bolao set estado = 'registrado' where id = :'bolao2';
select perfil_id as organizador from public.bolao_papel where bolao_id = :'bolao' and papel = 'organizador' \gset
select perfil_id as coorganizador from public.bolao_papel where bolao_id = :'bolao' and papel = 'coorganizador' \gset
select perfil_id as org2 from public.bolao_papel where bolao_id = :'bolao2' and papel = 'organizador' \gset
select pg_temp.jogo_da_ordem(:'bolao', 5) as jogo5, pg_temp.jogo_da_ordem(:'bolao', 6) as jogo6,
       pg_temp.jogo_da_ordem(:'bolao', 7) as jogo7, pg_temp.jogo_da_ordem(:'bolao', 8) as jogo8,
       pg_temp.jogo_da_ordem(:'bolao2', 1) as jogo_b2, gen_random_uuid() as prova \gset

insert into public.arquivo (id, bolao_id, categoria, bucket, storage_key, mime, bytes, hash, criado_em, enviado_por)
values (:'prova', :'bolao2', 'prova_registro', 'bilhetes-originais', :'bolao2' || '/' || :'prova' || '.jpg', 'image/jpeg', 1024, decode(repeat('cc', 32), 'hex'), now(), :'org2');

set local cota.agora = '2026-12-31 10:00-03';
select testes.entrar_como(:'organizador');
select public.marcar_registro_jogo(:'jogo5', 2, 'marcar-01') as marcada \gset
select is(:'marcada'::jsonb, jsonb_build_object('jogo_id', :'jogo5', 'status', 'registrado', 'versao', 1, 'registrados', 1, 'total', 8), 'marca com contagem');
select is(public.marcar_registro_jogo(:'jogo5', 2, 'marcar-01'), :'marcada'::jsonb, 'test_marcar_repetido_mesma_chave');
select is(public.marcar_registro_jogo(:'jogo5', 2, 'marcar-02'), :'marcada'::jsonb, 'outra chave não duplica registro já feito');
select throws_ok(format('select public.marcar_registro_jogo(%L, 3, %L)', :'jogo5', 'marcar-01'),
  'P0001', 'idempotencia_conflito', 'mesma chave com outro volante não é repetição');
select testes.sair();
select is((select count(*) from public.evento_auditoria where tipo = 'jogo_marcado' and bolao_id = :'bolao'), 1::bigint, 'um evento de marcação');

select testes.entrar_como(:'organizador');
select public.corrigir_registro_jogo(:'jogo5', '{4,10,17,22,44,55}', 'Atendente digitou 22', null, 'corrigir-01') as corrigida \gset
select is(:'corrigida'::jsonb->>'status', 'corrigido', 'correção com dezenas reais');
select is(public.corrigir_registro_jogo(:'jogo5', '{4,10,17,22,44,55}', 'Atendente digitou 22', null, 'corrigir-01'), :'corrigida'::jsonb, 'correção também idempotente');
select testes.sair();
select is((select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'jogo_corrigido'), 2::bigint, 'aviso ao participante e co-organizador, sem repetir');
select is((select custo_real_ct from public.registro_jogo where jogo_id = :'jogo5' and versao = 2), 600::bigint, 'custo real em centavos');

select testes.entrar_como(:'organizador');
select throws_ok(format('select public.corrigir_registro_jogo(%L, %L, %L, null, %L)', :'jogo6', '{4,10,17,22,44}', 'x', 'corrigir-02'),
  'P0001', 'dezenas_invalidas', 'cinco dezenas');
select throws_ok(format('select public.corrigir_registro_jogo(%L, %L, %L, null, %L)', :'jogo6', '{4,4,17,22,44,61}', 'x', 'corrigir-03'),
  'P0001', 'dezenas_invalidas', 'repetida e fora do universo');
select throws_ok(format('select public.corrigir_registro_jogo(%L, %L, %L, null, %L)', :'jogo5', '{4,10,17,22,44,55}', ' ', 'corrigir-04'),
  'P0001', 'motivo_obrigatorio', 'correção exige motivo');
select is(public.corrigir_registro_jogo(:'jogo5', null, 'Desfazer', null, 'corrigir-05')->>'status', 'desfeito', 'desfazer gera versão');
select is(public.marcar_registro_jogo(:'jogo5', 2, 'marcar-01'), :'marcada'::jsonb, 'repetição devolve resultado original após desfazer');
select is(public.marcar_registro_jogo(:'jogo5', 2, 'marcar-03')->>'versao', '4', 'nova chave permite remarcar jogo desfeito');

select testes.entrar_como(:'coorganizador');
select throws_ok(format('select public.marcar_registro_jogo(%L, 3, %L)', :'jogo7', 'marcar-04'), 'P0001', 'sem_permissao', 'co-organizador não marca');
select throws_ok(format('select public.corrigir_registro_jogo(%L, null, null, null, %L)', :'jogo5', 'corrigir-06'), 'P0001', 'sem_permissao', 'co-organizador não corrige');

select testes.entrar_como(:'org2');
select throws_ok(format('select public.corrigir_registro_jogo(%L, %L, %L, null, %L)', :'jogo_b2', '{1,2,3,4,5,6}', 'Bilhete diferente', 'corrigir-07'),
  'P0001', 'prova_obrigatoria', 'test_correcao_apos_conclusao_exige_prova');
set local cota.agora = '2026-12-31 19:59-03';
select is(public.corrigir_registro_jogo(:'jogo_b2', '{1,2,3,4,5,6,7}', 'Bilhete diferente', :'prova', 'corrigir-08')->>'status',
  'corrigido', 'correção com prova depois de concluir e antes do sorteio');
select testes.entrar_como(:'organizador');
set local cota.agora = '2026-12-31 20:00-03';
select throws_ok(format('select public.marcar_registro_jogo(%L, 3, %L)', :'jogo8', 'marcar-05'), 'P0001', 'prazo_encerrado', 'marcação fecha no sorteio');

select * from finish();
rollback;
