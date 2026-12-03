begin;
\ir _apoio/F09_cenarios.psql
select plan(24);

select pg_temp.bolao_montado() as bolao \gset
select pg_temp.bolao_montado() as bolao2 \gset
select pg_temp.bolao_montado(8, 2) as bolao3 \gset
select pg_temp.marcar_direto(:'bolao', 1, 149), pg_temp.marcar_direto(:'bolao2', 1, 150);
select pg_temp.jogo_da_ordem(:'bolao', 1) as jogo1, pg_temp.jogo_da_ordem(:'bolao', 150) as jogo150,
       pg_temp.jogo_da_ordem(:'bolao2', 1) as jogo_externo \gset
select array_agg(pg_temp.jogo_da_ordem(:'bolao3', x)) as todos_b3 from generate_series(1, 8) x \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select organizador_id as org2 from public.bolao where id = :'bolao2' \gset
select organizador_id as org3 from public.bolao where id = :'bolao3' \gset
select perfil_id as coorganizador from public.bolao_papel where bolao_id = :'bolao' and papel = 'coorganizador' \gset
select p.perfil_id as titular from public.participante p join public.cota c on c.titular_id = p.id
  where c.bolao_id = :'bolao' and c.numero = 1 \gset

set local cota.agora = '2026-12-31 15:00-03';
select testes.entrar_como(:'coorganizador');
select throws_ok(format('select public.concluir_registro(%L, 89400, array[%L]::uuid[], %L, %L)', :'bolao', :'jogo150', 'Motivo', 'registro-01'),
  'P0001', 'sem_permissao', 'co-organizador não conclui');
select testes.entrar_como(:'organizador');
select throws_ok(format('select public.concluir_registro(%L, 89400, %L, null, %L)', :'bolao', '{}', 'registro-02'),
  'P0001', 'registro_incompleto', 'falta declarar o jogo 150');

create function pg_temp.detalhe_conclusao(p_bolao uuid) returns text language plpgsql as $$
declare v_detalhe text;
begin
  perform public.concluir_registro(p_bolao, 89400, '{}', null, 'registro-02');
  return null;
exception when sqlstate 'P0001' then
  get stacked diagnostics v_detalhe = pg_exception_detail;
  return v_detalhe;
end;
$$;
select is(pg_temp.detalhe_conclusao(:'bolao')::jsonb, '[150]'::jsonb, 'detail traz ordens em JSON');
select throws_ok(format('select public.concluir_registro(%L, 89400, array[%L]::uuid[], %L, %L)', :'bolao', :'jogo1', 'Motivo', 'registro-03'),
  'P0001', 'particao_invalida', 'jogo marcado e declarado');
select throws_ok(format('select public.concluir_registro(%L, 89400, array[%L]::uuid[], %L, %L)', :'bolao', :'jogo_externo', 'Motivo', 'registro-04'),
  'P0001', 'particao_invalida', 'jogo de outro bolão');
select throws_ok(format('select public.concluir_registro(%L, 89400, array[%L]::uuid[], null, %L)', :'bolao', :'jogo150', 'registro-05'),
  'P0001', 'motivo_obrigatorio', 'declaração exige motivo');

select public.concluir_registro(:'bolao', 89400, array[:'jogo150']::uuid[], 'Lotérica fechou', 'registro-06') as resultado \gset
select is(:'resultado'::jsonb, '{"estado":"registrado","registrados":149,"nao_registrados":1,"esperado_ct":89400,"valor_pago_ct":89400,"diferenca_ct":0,"devolucao_total_ct":600}'::jsonb, 'retorno da conclusão parcial');
select is(public.concluir_registro(:'bolao', 89400, array[:'jogo150']::uuid[], 'Lotérica fechou', 'registro-06'),
  :'resultado'::jsonb, 'repetição após a transição devolve o mesmo resultado');
select is(jsonb_array_length(public.ler_devolucoes(:'bolao')), 36, 'organizador vê os 36 ajustes em X15');
select testes.entrar_como(:'titular');
select is(jsonb_array_length(public.ler_devolucoes(:'bolao')), 4, 'titular só vê as próprias parcelas');
select testes.sair();

select is((select estado from public.bolao where id = :'bolao'), 'registrado', 'transição montado → registrado');
select is((select status from interno.registro_vigente where jogo_id = :'jogo150'), 'nao_registrado', 'declaração vira versão');
select is((select sum(valor_ct) from public.ajuste_cota where bolao_id = :'bolao' and tipo = 'devolucao_jogo_nao_registrado'), 600::numeric, 'soma fecha em 600');
select is((select count(*) from public.ajuste_cota a join public.cota c on c.id = a.cota_id
  where a.bolao_id = :'bolao' and a.tipo = 'devolucao_jogo_nao_registrado' and c.numero <= 24 and a.valor_ct = 17 and a.estado = 'pendente'),
  24::bigint, 'cotas 1–24 recebem 17');
select is((select count(*) from public.ajuste_cota a join public.cota c on c.id = a.cota_id
  where a.bolao_id = :'bolao' and a.tipo = 'devolucao_jogo_nao_registrado' and c.numero > 24 and a.valor_ct = 16 and a.estado = 'pendente'),
  12::bigint, 'cotas 25–36 recebem 16');
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao'
  and tipo in ('jogos_nao_registrados_declarados','devolucao_proporcional_calculada','registro_concluido')),
  3::bigint, 'três eventos, sem repetir');
select is(interno.tem_aposta_registrada(:'bolao'), true, 'aposta registrada bloqueia cancelar');
select is((select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'registro_concluido'), 10::bigint, 'aviso de conclusão uma vez a cada membro');
select is((select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'jogos_nao_registrados'), 9::bigint, 'cada titular avisado uma vez');
select ok((select corpo from public.notificacao where bolao_id = :'bolao' and tipo = 'jogos_nao_registrados' and destinatario_id = :'titular') like '%0,68%',
  'aviso soma as parcelas do titular');

select testes.entrar_como(:'org2');
select is(public.concluir_registro(:'bolao2', 90600, '{}', null, 'registro-07')->>'diferenca_ct', '600', 'test_valor_diferente_particao_completa');
select testes.sair();
select is((select count(*) from public.ajuste_cota where bolao_id = :'bolao2' and tipo = 'devolucao_jogo_nao_registrado'), 0::bigint,
  'diferença de valor não inventa devolução');

select testes.entrar_como(:'org3');
select throws_ok(format('select public.concluir_registro(%L, 0, %L, %L, %L)', :'bolao3', :'todos_b3', 'Não registrei', 'registro-08'),
  'P0001', 'nenhuma_aposta_registrada', 'zero registrados');
set local cota.agora = '2026-12-31 20:00-03';
select throws_ok(format('select public.concluir_registro(%L, 0, %L, null, %L)', :'bolao3', '{}', 'registro-09'),
  'P0001', 'prazo_encerrado', 'conclusão fecha no sorteio');

select * from finish();
rollback;
