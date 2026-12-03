-- F07.3: ler_resumo_sugestoes e interno.ranking_sugestoes (RF1, RF3, L-33, L-34).
begin;
\ir _apoio/F07_cenarios.psql
select plan(15);

select testes.bolao_sugestoes() as c \gset
select (:'c'::jsonb ->> 'bolao')::uuid as bolao,
       (:'c'::jsonb ->> 'organizador')::uuid as organizador,
       (:'c'::jsonb ->> 'coorganizador')::uuid as coorganizador,
       (:'c'::jsonb ->> 'perfil_a')::uuid as perfil_a,
       (:'c'::jsonb ->> 'perfil_b')::uuid as perfil_b,
       (:'c'::jsonb ->> 'perfil_f')::uuid as perfil_f,
       (:'c'::jsonb ->> 'perfil_nao_pago')::uuid as perfil_nao_pago,
       (:'c'::jsonb ->> 'perfil_fora')::uuid as perfil_fora \gset

-- participante A lê resumo agregado e só a própria sugestão
select testes.entrar_como(:'perfil_a');
select public.ler_resumo_sugestoes(:'bolao') as res_a \gset
select is(:'res_a'::jsonb ->> 'pessoas_que_sugeriram', '4', 'RF3: F saiu (L-34), E é surpresinha');
select is(:'res_a'::jsonb ->> 'total_dezenas', '21', '6+6+6+3 = 21 dezenas');
select is(:'res_a'::jsonb -> 'minha' -> 'dezenas', '[4,10,17,23,41,58]'::jsonb, 'A vê a própria sugestão');
select is((:'res_a'::jsonb ->> 'posso_sugerir')::boolean, true, 'A pago em bolão aberto pode sugerir');
select ok(not (:'res_a'::jsonb ? 'ranking'), 'sem ranking antes do fechamento');

-- RF1 (L-33): organizador e co-organizador não veem sugestões alheias
select testes.entrar_como(:'organizador');
select is((public.ler_resumo_sugestoes(:'bolao')) -> 'minha', 'null'::jsonb, 'RF1: organizador não vê sugestões alheias');
select throws_ok(format('select interno.ranking_sugestoes(%L)', :'bolao'), '42501', null, 'cliente não chama a contagem interna');

select testes.entrar_como(:'coorganizador');
select is((public.ler_resumo_sugestoes(:'bolao')) -> 'minha', 'null'::jsonb, 'RF1: co-organizador não vê sugestões alheias');

-- participante sem cota paga vê contagens mas posso_sugerir = false e minha = null
select testes.entrar_como(:'perfil_nao_pago');
select is((public.ler_resumo_sugestoes(:'bolao') ->> 'posso_sugerir')::boolean, false, 'não pago tem posso_sugerir false');

-- não membro recebe sem_permissao
select testes.entrar_como(:'perfil_fora');
select throws_ok(format('select public.ler_resumo_sugestoes(%L)', :'bolao'), 'P0001', 'sem_permissao', 'não membro não lê resumo');

-- contagem interna (service/dono): 1 voto por participante (A tem 2 cotas e vale 1), ordem de transporte
select testes.sair();
select is(
  interno.ranking_sugestoes(:'bolao') -> 0,
  '{"dezena":10,"votos":4}'::jsonb,
  'dezena 10 com 4 votos (A tem 2 cotas e vale 1 voto)'
);
-- RF3 (L-34): sugestão de F continua gravada mas suas dezenas exclusivas (1 e 2) não entram no ranking
select ok(
  not exists (
    select 1 from jsonb_array_elements(interno.ranking_sugestoes(:'bolao')) x
     where (x ->> 'dezena')::int in (1, 2)
  ),
  'RF3: dezenas exclusivas de F (reembolsado) fora do ranking (L-34)'
);

-- bolão fechado libera ranking agregado para membros, sem nomes e sem vazar sugestões individuais
select testes.definir_estado(:'bolao', 'fechado');
select testes.entrar_como(:'perfil_b');
select is(
  jsonb_array_length(public.ler_resumo_sugestoes(:'bolao') -> 'ranking'),
  12,
  'ranking com 12 dezenas depois do fechamento'
);
select is(
  (public.ler_resumo_sugestoes(:'bolao') ->> 'posso_sugerir')::boolean,
  false,
  'depois do fechamento posso_sugerir é false'
);

-- bolão vazio sem sugestões devolve [] no ranking interno
select testes.sair();
select testes.criar_bolao(:'organizador', 'aberto', 'Bolão Vazio') as bolao_vazio \gset
select is(interno.ranking_sugestoes(:'bolao_vazio'), '[]'::jsonb, 'bolão sem sugestões retorna ranking vazio');

select * from finish();
rollback;
