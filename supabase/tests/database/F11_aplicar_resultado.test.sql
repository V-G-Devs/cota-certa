-- F11.6: ler_entrada_conferencia e aplicar_resultado (validação, combinatória §8.3, idempotência,
-- provisório sem aviso de prêmio, oficial com transição e avisos, retificação pós-rateio).
begin;
\ir _apoio/F11_cenarios.psql
select plan(13);

-- jogo 1: 6 dezenas com 4 acertos; jogo 2: 8 dezenas com 5; jogo 3: 8 dezenas com 6;
-- jogo 5 registrado (corrigido) com dezenas reais 04,10,17,22,44,55 (5 acertos); jogo 4 = mesmo do 5, não registrado
select testes.cenario_bolao('registrado', testes.jogos_casos_8_3(), '{1,2,3,5}') as id \gset b_
select testes.entrar_servico();
select (interno.propor_resultado(testes.concurso(0), 'manual', '{4,10,17,29,44,55}', '{}', null, testes.operador('ana'))).id as id \gset r_
select interno.confirmar_resultado(:'r_id', testes.operador('bia'), '{4,10,17,29,44,55}', '{}');

select is(
  jsonb_array_length(interno.ler_entrada_conferencia(:'b_id', :'r_id') -> 'jogos'),
  5,
  'ler_entrada_conferencia traz os 5 jogos selados'
);

select throws_ok(
  format($$ select interno.aplicar_resultado(%L, %L, '[]') $$, :'b_id', :'r_id'),
  'P0001', 'conferencia_inconsistente', 'recusa conferência incompleta'
);

select is(
  interno.aplicar_resultado(:'b_id', :'r_id', testes.conferencia_esperada_8_3(:'b_id')) ->> 'estado_bolao',
  'sorteado',
  'oficial leva bolão registrado a sorteado'
);

select testes.sair();
select is(
  (select c.contagens from public.conferencia_jogo c join public.jogo j on j.id = c.jogo_id
    where c.bolao_id = :'b_id' and j.ordem = 2),
  '{"sena":0,"quina":3,"quadra":15}'::jsonb,
  'jogo 2 (8 dezenas, 5 acertos): 3 quinas e 15 quadras'
);

select is(
  (select c.contagens from public.conferencia_jogo c join public.jogo j on j.id = c.jogo_id
    where c.bolao_id = :'b_id' and j.ordem = 3),
  '{"sena":1,"quina":12,"quadra":15}'::jsonb,
  'jogo 3 (8 dezenas, 6 acertos): 1 sena, 12 quinas e 15 quadras'
);

select is(
  (select c.vale_para_premio from public.conferencia_jogo c join public.jogo j on j.id = c.jogo_id
    where c.bolao_id = :'b_id' and j.ordem = 4),
  false,
  'não registrado: teria acertado, sem prêmio'
);

-- idempotente: segunda chamada não duplica evento nem aviso
select testes.entrar_servico();
select interno.aplicar_resultado(:'b_id', :'r_id', testes.conferencia_esperada_8_3(:'b_id'));
select testes.sair();

select is(
  (select count(*) from public.evento_auditoria where bolao_id = :'b_id' and tipo = 'resultado_aplicado'),
  1::bigint,
  'idempotente: evento resultado_aplicado gravado só uma vez'
);

select is(
  (select count(*) from public.notificacao where tipo = 'resultado_conferido' and bolao_id = :'b_id'),
  (select count(*) from testes.membros(:'b_id')),
  'um aviso resultado_conferido por membro do bolão'
);

-- provisório não avisa prêmio e não muda estado
select testes.cenario_bolao('registrado', testes.jogos_casos_8_3(), '{1}') as id \gset p_
select testes.entrar_servico();
select interno.aplicar_resultado(:'p_id', testes.resultado_provisorio(0), testes.conferencia_esperada_8_3(:'p_id'));
select testes.sair();

select is(
  (select count(*) from public.notificacao where bolao_id = :'p_id' and tipo like 'resultado_%'),
  0::bigint,
  'resultado provisório não envia aviso de prêmio (L-43)'
);

select is(
  (select estado from public.bolao where id = :'p_id'),
  'registrado',
  'resultado provisório não muda estado do bolão'
);

-- registro_nao_declarado recusado
select testes.cenario_bolao('montado_nao_declarado', testes.jogos_casos_8_3(), '{}') as id \gset n_
select testes.entrar_servico();
select throws_ok(
  format($$ select interno.aplicar_resultado(%L, %L, testes.conferencia_esperada_8_3(%L)) $$, :'n_id', :'r_id', :'n_id'),
  'P0001', 'registro_nao_declarado', 'recusa bolão com registro não declarado'
);

-- Retificação depois do rateio: não muda estado de bolão rateado, grava resultado_corrigido e alerta equipe
select testes.cenario_bolao('rateado', testes.jogos_casos_8_3(), '{1,2,3,5}') as id \gset rat_
select (interno.propor_resultado(testes.concurso(0), 'manual', '{4,10,17,29,44,56}', '{}', null, testes.operador('ana'), 'retificacao teste')).id as id \gset r2_
select interno.confirmar_resultado(:'r2_id', testes.operador('bia'), '{4,10,17,29,44,56}', '{}');

select is(
  interno.aplicar_resultado(:'rat_id', :'r2_id', testes.conferencia_esperada_8_3(:'rat_id', '{4,10,17,29,44,56}')) ->> 'estado_bolao',
  'rateado',
  'retificação não altera estado de bolão já rateado'
);

select testes.sair();
select ok(
  exists (
    select 1 from public.evento_auditoria
     where bolao_id = :'rat_id'
       and tipo = 'resultado_corrigido'
       and (dados_publicaveis ->> 'dezenas_mudaram')::boolean = true
  )
  and exists (
    select 1 from public.ocorrencia
     where bolao_id = :'rat_id'
       and tipo = 'resultado_equipe'
  ),
  'retificação pós-rateio grava resultado_corrigido e abre ocorrência crítica'
);

select * from finish();
rollback;
