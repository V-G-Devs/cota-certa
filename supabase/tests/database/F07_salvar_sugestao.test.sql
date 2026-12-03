-- F07.2: RPC salvar_sugestao (dezenas ou surpresinha, prazo pelo servidor, cota paga, evento anônimo).
begin;
\ir _apoio/F07_cenarios.psql
select plan(17);

select testes.bolao_sugestoes() as c \gset
select (:'c'::jsonb ->> 'bolao')::uuid as bolao,
       (:'c'::jsonb ->> 'perfil_a')::uuid as perfil_a,
       (:'c'::jsonb ->> 'perfil_f')::uuid as perfil_f,
       (:'c'::jsonb ->> 'perfil_nao_pago')::uuid as perfil_nao_pago \gset

select count(*)::int as avisos_antes from public.notificacao where bolao_id = :'bolao' \gset

select testes.entrar_como(:'perfil_a');

-- grava em ordem crescente e retorna estrutura esperada
select public.salvar_sugestao(:'bolao', '{58,6,10,17,23,41}') as r1 \gset
select is(:'r1'::jsonb -> 'dezenas', '[6,10,17,23,41,58]'::jsonb, 'grava em ordem crescente');
select is(:'r1'::jsonb -> 'surpresinha', 'false'::jsonb, 'surpresinha false');
select ok(:'r1'::jsonb ? 'atualizada_em' and :'r1'::jsonb ? 'pode_alterar_ate', 'retorna timestamps');

-- surpresinha limpa dezenas
select is((public.salvar_sugestao(:'bolao', null, true)) -> 'dezenas', 'null'::jsonb, 'surpresinha limpa as dezenas');

-- RF4: dezenas inválidas (7 dezenas, repetida, fora de 1..60, vazia, nula)
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{1,2,3,4,5,6,7}'), 'P0001', 'dezenas_invalidas', 'RF4: 7 dezenas');
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{10,10}'), 'P0001', 'dezenas_invalidas', 'RF4: dezena repetida');
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{0,61}'), 'P0001', 'dezenas_invalidas', 'RF4: fora de 1..60');
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{}'), 'P0001', 'dezenas_invalidas', 'RF4: lista vazia');
select throws_ok(format('select public.salvar_sugestao(%L, null, false)', :'bolao'), 'P0001', 'dezenas_invalidas', 'RF4: nula sem surpresinha');

-- participante não pago e desistente/reembolsado -> cota_nao_paga
select testes.entrar_como(:'perfil_nao_pago');
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{1}'), 'P0001', 'cota_nao_paga', 'sem cota paga recusa');

select testes.entrar_como(:'perfil_f');
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{1}'), 'P0001', 'cota_nao_paga', 'reembolsado/desistente recusa');

-- modo sem sugestões -> modo_sem_sugestoes
select testes.sair();
update public.bolao set modo_numeros = 'surpresinha' where id = :'bolao';
select testes.entrar_como(:'perfil_a');
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{1,2}'), 'P0001', 'modo_sem_sugestoes', 'modo surpresinha recusa');

-- RF2: último segundo antes de fecha_em aceita; 1s depois recusa mesmo estado ainda aberto
select testes.sair();
update public.bolao set modo_numeros = 'sugestoes' where id = :'bolao';
select testes.definir_fecha_em(:'bolao', now() + interval '1 second');
select testes.entrar_como(:'perfil_a');
select is((public.salvar_sugestao(:'bolao', '{7,3}')) -> 'dezenas', '[3,7]'::jsonb, 'RF2: 1s antes de fecha_em aceita');

select testes.sair();
select testes.definir_fecha_em(:'bolao', now() - interval '1 second'); -- estado ainda aberto
select testes.entrar_como(:'perfil_a');
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{1}'), 'P0001', 'sugestoes_encerradas', 'RF2: 1s após fecha_em recusa');

-- evento sugestao_salva sem dezenas e sem ator_ref; nenhum aviso gerado
select testes.sair();
select is(
  (select dados_publicaveis from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'sugestao_salva' order by seq desc limit 1),
  '{}'::jsonb,
  'evento sem dezenas'
);
select is(
  (select ator_ref from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'sugestao_salva' order by seq desc limit 1),
  null::uuid,
  'evento sem participante (ator_ref nulo)'
);
select is(
  (select count(*)::int from public.notificacao where bolao_id = :'bolao'),
  :avisos_antes,
  'nenhum aviso gerado ao salvar sugestão'
);

select * from finish();
rollback;
