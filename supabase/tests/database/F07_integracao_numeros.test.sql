-- F07 integração: ciclo completo com papéis reais (salvar, trocar, desfazer pagamento, repagar,
-- desistência + devolução L-34, sigilo do organizador/co-organizador L-33, fechamento com ranking
-- e integridade da cadeia de auditoria).
begin;
\ir _apoio/F07_cenarios.psql
select plan(12);

select testes.bolao_aberto(10, 2500, 'INTF07', 'Bolão Integração F07') as bolao \gset
update public.bolao set modo_numeros = 'sugestoes', fecha_em = now() + interval '1 day' where id = :'bolao';
select testes.organizador(:'bolao') as org \gset
select testes.criar_usuario('+5511966660001', 'Ana Int') as ana \gset
select testes.criar_usuario('+5511966660002', 'Bruno Int') as bruno \gset
select testes.criar_usuario('+5511966660003', 'Carla Coorg') as coorg \gset
select testes.criar_usuario('+5511966660004', 'Duda Transf') as duda \gset
select testes.aceitar_documentos(:'ana');
select testes.aceitar_documentos(:'bruno');
select testes.aceitar_documentos(:'coorg');
select testes.aceitar_documentos(:'duda');
select testes.dar_papel(:'bolao', :'coorg', 'coorganizador');

select testes.reservar(:'bolao', :'ana', 2) as res_ana \gset
select testes.reservar(:'bolao', :'bruno', 1) as res_bruno \gset
select testes.reservar(:'bolao', :'duda', 1) as res_duda \gset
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

-- 6) Ana transfere 1 cota paga para Duda (eaeb56e) e depois desiste da sua reserva:
-- Ana sai do ranking, mas Duda mantém a cota transferida paga, pode sugerir e entra no ranking.
select testes.sair();
select id as cota_ana_1 from public.cota where reserva_id = :'res_ana' order by numero limit 1 \gset
select id as part_duda from public.participante where bolao_id = :'bolao' and perfil_id = :'duda' \gset
select testes.entrar_como(:'org');
select public.transferir_cota(:'cota_ana_1', :'part_duda', 'acerto entre amigas', 'int-f07-tr-001');
select testes.entrar_como(:'ana');
select public.registrar_desistencia(:'res_ana', 'so vou ficar fora', 'int-f07-desist-ana');
select testes.entrar_como(:'duda');
select is((public.salvar_sugestao(:'bolao', '{12,34}')) -> 'dezenas', '[12,34]'::jsonb, 'Duda com cota transferida salva sugestão mesmo após desistência da reserva original');
select is((public.ler_resumo_sugestoes(:'bolao')) ->> 'pessoas_que_sugeriram', '1', 'Ana desistiu e saiu; só Duda conta');
select is((public.ler_resumo_sugestoes(:'bolao') ->> 'posso_sugerir')::boolean, true, 'Duda segue elegível para alterar sugestão');

-- 7) Fecha o bolão: ranking traz só as 2 dezenas de Duda
select testes.sair();
select testes.definir_estado(:'bolao', 'fechado');
select testes.entrar_como(:'duda');
select is(
  public.ler_resumo_sugestoes(:'bolao') -> 'ranking',
  '[{"dezena":12,"votos":1},{"dezena":34,"votos":1}]'::jsonb,
  'ranking após fechamento contém só dezenas elegíveis'
);

-- 8) Cadeia de auditoria íntegra após todo o fluxo
select testes.sair();
select is(interno.primeira_quebra_cadeia(:'bolao'), null, 'cadeia de auditoria íntegra após F07');

select * from finish();
rollback;
