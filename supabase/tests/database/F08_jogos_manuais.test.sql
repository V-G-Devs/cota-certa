-- F08 (revisão, item 4): modo "Eu escolho os números" (D-13.1). O organizador informa os jogos na
-- aba Manual da E02 (`salvar_jogos_manuais`); a montagem recebe `jogos_manuais` e completa a sobra
-- com surpresinha (item 19). Os jogos manuais entram no hash da base: salvar pede remontagem, e
-- depois do corte trocam só a parte manual do hash final (as cotas continuam congeladas).
begin;
\ir _apoio/F08_cenarios.psql
select plan(19);

set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 17:00:00-03';

select vault.create_secret('http://127.0.0.1:54321/functions/v1', 'url_funcoes', 'teste f08 manual');
select vault.create_secret('token-teste-f08', 'token_servico', 'teste f08 manual');

-- 4 cotas de 25,00 (3 pagas, 1 informada): orçamento no fechamento 75,00 = 12 jogos de 6.
select pg_temp.bolao_fechavel(4, 3, 1, 2500) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select perfil_id as coorganizador from public.bolao_papel
 where bolao_id = :'bolao' and papel = 'coorganizador' and ativo limit 1 \gset

-- Fora do modo manual a aba não existe.
select testes.entrar_como(:'organizador');
select throws_ok(
  format($$ select public.salvar_jogos_manuais(%L, '[[1,2,3,4,5,6]]'::jsonb) $$, :'bolao'),
  'P0001', 'modo_sem_jogos_manuais', 'fora do modo "Eu escolho" recusa (D-13.1)'
);
select testes.sair();
update public.bolao set modo_numeros = 'manual' where id = :'bolao';

select testes.entrar_como(:'coorganizador');
select throws_ok(
  format($$ select public.salvar_jogos_manuais(%L, '[[1,2,3,4,5,6]]'::jsonb) $$, :'bolao'),
  'P0001', 'sem_permissao', 'só o organizador informa os jogos'
);

select testes.entrar_como(:'organizador');
select throws_ok(
  format($$ select public.salvar_jogos_manuais(%L, '[[1,2,3,4,5]]'::jsonb) $$, :'bolao'),
  'P0001', 'dezenas_invalidas', 'jogo com 5 dezenas recusa'
);
select throws_ok(
  format($$ select public.salvar_jogos_manuais(%L, '[[1,2,3,4,5,61]]'::jsonb) $$, :'bolao'),
  'P0001', 'dezenas_invalidas', 'dezena fora de 1..60 recusa'
);
select throws_ok(
  format($$ select public.salvar_jogos_manuais(%L, '[[1,2,3,4,5,5]]'::jsonb) $$, :'bolao'),
  'P0001', 'dezenas_invalidas', 'dezena repetida no jogo recusa'
);
select throws_ok(
  format($$ select public.salvar_jogos_manuais(%L, '[[1,2,3,4,5,6],[6,5,4,3,2,1,7]]'::jsonb) $$, :'bolao'),
  'P0001', 'jogos_repetidos', 'dois jogos com 6 dezenas em comum recusam'
);

-- Antes do fechamento (aberto) já pode informar; grava em ordem crescente.
select is(
  public.salvar_jogos_manuais(:'bolao', '[[60,2,3,4,5,1],[10,11,12,13,14,15,16]]'::jsonb) -> 'jogos',
  '[[1,2,3,4,5,60],[10,11,12,13,14,15,16]]'::jsonb,
  'salva os jogos em ordem crescente'
);
select testes.sair();

-- Fechamento: a entrada da montagem leva os jogos manuais.
set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao');
select is(
  interno.ler_entrada_montagem(:'bolao') -> 'jogos_manuais',
  '[[1,2,3,4,5,60],[10,11,12,13,14,15,16]]'::jsonb,
  'ler_entrada_montagem entrega os jogos manuais'
);

-- Orçamento atual 75,00: um jogo de 10 dezenas (1.260,00) não cabe.
select testes.entrar_como(:'organizador');
select throws_ok(
  format($$ select public.salvar_jogos_manuais(%L, '[[1,2,3,4,5,6,7,8,9,10]]'::jsonb) $$, :'bolao'),
  'P0001', 'orcamento_excedido', 'jogos manuais acima do dinheiro confirmado recusam'
);
select testes.sair();

-- Trocar os jogos nas 2 h muda o hash da base e pede uma nova candidata provisória.
select encode(interno.hash_base(:'bolao'), 'hex') as hash_antes \gset
select count(*) as fila_antes from net.http_request_queue \gset
select count(*) as eventos_antes from public.evento_auditoria
 where bolao_id = :'bolao' and tipo = 'jogos_manuais_salvos' \gset
select testes.entrar_como(:'organizador');
select public.salvar_jogos_manuais(:'bolao', '[[1,2,3,4,5,6],[7,8,9,10,11,12]]'::jsonb);
select testes.sair();
select isnt(encode(interno.hash_base(:'bolao'), 'hex'), :'hash_antes', 'jogos manuais entram no hash da base');
select is((select count(*) from net.http_request_queue) - :'fila_antes'::bigint, 1::bigint,
  'salvar nas 2 h pede uma remontagem');
select is(
  (select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'jogos_manuais_salvos')
    - :'eventos_antes'::bigint,
  1::bigint, 'um evento jogos_manuais_salvos'
);

-- Salvar os mesmos jogos de novo não grava evento nem pede montagem.
select count(*) as fila_antes from net.http_request_queue \gset
select testes.entrar_como(:'organizador');
select public.salvar_jogos_manuais(:'bolao', '[[6,5,4,3,2,1],[7,8,9,10,11,12]]'::jsonb);
select testes.sair();
select is((select count(*) from net.http_request_queue) - :'fila_antes'::bigint, 0::bigint,
  'mesmos jogos não pedem montagem de novo');

-- Corte: o hash final é o da base congelada com os jogos manuais.
set local cota.agora = '2026-12-30 20:00:00-03';
select interno.finalizar_conciliacao(:'bolao');
select is(
  (select base_final_hash from public.fechamento where bolao_id = :'bolao'),
  interno.hash_base_final(:'bolao'),
  'hash final = cotas congeladas + jogos manuais'
);

-- Depois do corte (revisão na E02) ainda pode trocar os jogos: muda só a parte manual do hash final
-- e pede a montagem final.
select encode(base_final_hash, 'hex') as final_antes from public.fechamento where bolao_id = :'bolao' \gset
select count(*) as fila_antes from net.http_request_queue \gset
set local cota.agora = '2026-12-30 20:30:00-03';
select testes.entrar_como(:'organizador');
select public.salvar_jogos_manuais(:'bolao', '[[1,2,3,4,5,6]]'::jsonb);
select testes.sair();
select isnt(
  (select encode(base_final_hash, 'hex') from public.fechamento where bolao_id = :'bolao'),
  :'final_antes', 'hash final muda com os novos jogos manuais'
);
select is((select count(*) from net.http_request_queue) - :'fila_antes'::bigint, 1::bigint,
  'pede a montagem final');
select is(
  interno.ler_entrada_montagem(:'bolao') -> 'jogos_manuais',
  '[[1,2,3,4,5,6]]'::jsonb,
  'a montagem final recebe os jogos novos'
);

-- A E02 do organizador mostra o modo e os jogos manuais.
select testes.entrar_como(:'organizador');
select is(
  public.ler_fechamento(:'bolao') -> 'jogos_manuais',
  '[[1,2,3,4,5,6]]'::jsonb,
  'ler_fechamento entrega os jogos manuais ao organizador'
);
select testes.sair();

-- Bolão cancelado não aceita jogos.
update public.bolao set estado = 'cancelado', cancelado_motivo = 'teste' where id = :'bolao';
select testes.entrar_como(:'organizador');
select throws_ok(
  format($$ select public.salvar_jogos_manuais(%L, '[[1,2,3,4,5,7]]'::jsonb) $$, :'bolao'),
  'P0001', 'estado_invalido', 'bolão cancelado recusa'
);
select testes.sair();

select * from finish();
rollback;
