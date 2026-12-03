-- F08.2: forma canônica da lista (lista-v1) e da entrada (entrada-v1) conferidas pelos vetores de ouro.
begin;
\ir _apoio/F08_cenarios.psql
select plan(6);

select pg_temp.lista_vetor() as lista_vetor \gset
select '00000000-0000-0000-0000-000000000001'::uuid as bolao_vetor \gset

select is(
  interno.canonico_lista_v1(:'lista_vetor', '2026-12-30T23:04:00Z'::timestamptz),
  '{"bolao_id":"00000000-0000-0000-0000-000000000001","concurso":3100,"config_versao":1,"formato":"so6","jogos":[{"custo_ct":600,"dezenas":[6,10,17,23,41,58],"ordem":1},{"custo_ct":600,"dezenas":[3,10,17,29,44,51],"ordem":2}],"selada_em":"2026-12-30T23:04:00Z","v":"lista-v1"}',
  'canônico igual ao vetor de ouro vetores/selo.json'
);

select is(
  encode(extensions.digest(interno.canonico_lista_v1(:'lista_vetor', '2026-12-30T23:04:00Z'::timestamptz), 'sha256'), 'hex'),
  'c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541',
  'SHA-256 do vetor de ouro'
);

select is(
  interno.codigo_publico(decode('c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541', 'hex')),
  'C028-3EBE',
  'código público do vetor de ouro'
);

select is(
  encode(interno.semente_do_bolao(:'bolao_vetor'), 'hex'),
  '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f',
  'semente decifrada bate com o vetor'
);

select matches(
  interno.canonico_entrada_v1(:'bolao_vetor'),
  '^\{"compromisso":"[0-9a-f]{64}","formato":"so6","modo_numeros":"[a-z_]+","ranking":\[.*\],"v":"entrada-v1"\}$',
  'entrada canônica com chaves em ordem, sem semente'
);

-- Confere vetor de ouro de entradaHash (vetores/semente.json) com sugestões pagas
do $$
declare
  v_bolao uuid := '00000000-0000-0000-0000-000000000001'::uuid;
  v_org uuid := (select organizador_id from public.bolao where id = v_bolao);
  v_p1 uuid := testes.criar_usuario(pg_temp.proximo_telefone(), 'V1');
  v_p2 uuid := testes.criar_usuario(pg_temp.proximo_telefone(), 'V2');
  v_p3 uuid := testes.criar_usuario(pg_temp.proximo_telefone(), 'V3');
  v_p4 uuid := testes.criar_usuario(pg_temp.proximo_telefone(), 'V4');
  v_pa1 uuid; v_pa2 uuid; v_pa3 uuid; v_pa4 uuid;
begin
  insert into public.participante (bolao_id, perfil_id, nome_curto, status, origem)
  values (v_bolao, v_p1, 'V1', 'ativo', 'app') returning id into v_pa1;
  insert into public.participante (bolao_id, perfil_id, nome_curto, status, origem)
  values (v_bolao, v_p2, 'V2', 'ativo', 'app') returning id into v_pa2;
  insert into public.participante (bolao_id, perfil_id, nome_curto, status, origem)
  values (v_bolao, v_p3, 'V3', 'ativo', 'app') returning id into v_pa3;
  insert into public.participante (bolao_id, perfil_id, nome_curto, status, origem)
  values (v_bolao, v_p4, 'V4', 'ativo', 'app') returning id into v_pa4;

  insert into public.cota (bolao_id, numero, titular_id, estado, valor_ct) values
    (v_bolao, 1, v_pa1, 'paga', 600),
    (v_bolao, 2, v_pa2, 'paga', 600),
    (v_bolao, 3, v_pa3, 'paga', 600),
    (v_bolao, 4, v_pa4, 'paga', 600);

  -- Votos esperados: [6,2],[10,4],[17,3],[23,3],[41,1],[58,1]
  insert into public.sugestao (bolao_id, participante_id, dezenas, surpresinha) values
    (v_bolao, v_pa1, '{6,10,17,23,41,58}', false),
    (v_bolao, v_pa2, '{6,10,17,23}', false),
    (v_bolao, v_pa3, '{10,17,23}', false),
    (v_bolao, v_pa4, '{10}', false);
end $$;

select is(
  encode(extensions.digest(interno.canonico_entrada_v1(:'bolao_vetor'), 'sha256'), 'hex'),
  'cbb4bba7b8b01df00b498e74c12c6da840f30eccb79d1eedbf872b6a33613efb',
  'SHA-256 de canonico_entrada_v1 bate com vetores/semente.json'
);

select * from finish();
rollback;
