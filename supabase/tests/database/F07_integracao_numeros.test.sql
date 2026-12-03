-- F07 integração: ciclo completo com papéis reais (salvar, trocar, desfazer pagamento, repagar,
-- desistência + devolução L-34, sigilo do organizador/co-organizador L-33, fechamento com ranking
-- e integridade da cadeia de auditoria).
begin;
\ir _apoio/F07_cenarios.psql
select plan(9);

select testes.bolao_aberto(10, 2500, 'INTF07', 'Bolão Integração F07') as bolao \gset
update public.bolao set modo_numeros = 'sugestoes', fecha_em = now() + interval '1 day' where id = :'bolao';
select testes.organizador(:'bolao') as org \gset
select testes.criar_usuario('+5511966660001', 'Ana Int') as ana \gset
select testes.criar_usuario('+5511966660002', 'Bruno Int') as bruno \gset
select testes.criar_usuario('+5511966660003', 'Carla Coorg') as coorg \gset
select testes.aceitar_documentos(:'ana');
select testes.aceitar_documentos(:'bruno');
select testes.aceitar_documentos(:'coorg');
select testes.dar_papel(:'bolao', :'coorg', 'coorganizador');

select testes.reservar(:'bolao', :'ana', 2) as res_ana \gset
select testes.reservar(:'bolao', :'bruno', 1) as res_bruno \gset
select testes.pagar(:'res_ana');
select testes.pagar(:'res_bruno');

-- 1) Ana e Bruno salvam sugestões pela RPC real
select testes.entrar_como(:'ana');
select is((public.salvar_sugestao(:'bolao', '{60,10,5}')) -> 'dezenas', '[5,10,60]'::jsonb, 'Ana salva 3 dezenas ordenadas');
select testes.entrar_como(:'bruno');
select is((public.salvar_sugestao(:'bolao', '{10,20}')) -> 'dezenas', '[10,20]'::jsonb, 'Bruno salva 2 dezenas');

-- 2) Organizador vê só agregado, nunca dezenas individuais
select testes.entrar_como(:'org');
select is((public.ler_resumo_sugestoes(:'bolao')) ->> 'pessoas_que_sugeriram', '2', 'organizador vê 2 pessoas');
select is((public.ler_resumo_sugestoes(:'bolao')) -> 'minha', 'null'::jsonb, 'organizador não vê sugestão de participantes');

-- 3) Pagamento de Bruno é desfeito (F06.5): sugestão fica gravada mas sai da contagem
select public.conciliar_pagamentos_manuais(
  :'bolao',
  jsonb_build_array(jsonb_build_object('reserva_id', :'res_bruno', 'decisao', 'desfazer', 'motivo', 'erro de extrato')),
  'int-f07-desf-001'
);
select is((public.ler_resumo_sugestoes(:'bolao')) ->> 'pessoas_que_sugeriram', '1', 'com pagamento desfeito, Bruno sai da contagem');

-- 4) Bruno é confirmado novamente: volta para a contagem sem precisar ressugerir
select public.conciliar_pagamentos_manuais(
  :'bolao',
  jsonb_build_array(jsonb_build_object('reserva_id', :'res_bruno', 'decisao', 'confirmar', 'meio', 'dinheiro')),
  'int-f07-conf-002'
);
select is((public.ler_resumo_sugestoes(:'bolao')) ->> 'pessoas_que_sugeriram', '2', 'reconfirmado, Bruno volta à contagem');

-- 5) Bruno desiste (mesmo antes da devolução já sai do ranking)
select testes.entrar_como(:'bruno');
select public.registrar_desistencia(:'res_bruno', 'mudei de ideia', 'int-f07-desist-001');
select testes.entrar_como(:'coorg');
select is((public.ler_resumo_sugestoes(:'bolao')) ->> 'pessoas_que_sugeriram', '1', 'desistente sai imediatamente da contagem');

-- 6) Fecha o bolão: ranking traz só as 3 dezenas de Ana
select testes.sair();
select testes.definir_estado(:'bolao', 'fechado');
select testes.entrar_como(:'ana');
select is(
  public.ler_resumo_sugestoes(:'bolao') -> 'ranking',
  '[{"dezena":5,"votos":1},{"dezena":10,"votos":1},{"dezena":60,"votos":1}]'::jsonb,
  'ranking após fechamento contém só dezenas elegíveis'
);

-- 7) Cadeia de auditoria íntegra após todo o fluxo
select testes.sair();
select is(interno.primeira_quebra_cadeia(:'bolao'), null, 'cadeia de auditoria íntegra após F07');

select * from finish();
rollback;
