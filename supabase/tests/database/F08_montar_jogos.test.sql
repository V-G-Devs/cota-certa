-- F08.4: entrada da montagem, gravação da candidata versionada, validação de repetição,
-- trigger de remontagem e sweep repedir_montagens (test_sweep_repede_montagem).
begin;
\ir _apoio/F08_cenarios.psql
select plan(15);

-- 40 cotas, 36 pagas (90.000 ct), 2 informadas, 2 reservadas
select pg_temp.bolao_fechavel(40, 36, 2, 2500) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset

set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao');

-- 1) Entrada da montagem com orçamento provisório = 36 * 2500 = 90000
select is(
  (interno.ler_entrada_montagem(:'bolao') ->> 'orcamento_ct')::bigint,
  90000::bigint,
  'orçamento provisório = 36 x 2.500'
);

-- 2) Lista válida de 150 jogos so6 (custo 90000, sobra 0)
select pg_temp.lista_json_so6(150, 90000, 600) as lista150 \gset
select interno.montar_jogos(:'bolao', 'provisoria', interno.hash_base(:'bolao'), :'lista150'::jsonb) as lista_v1 \gset
select isnt(:'lista_v1'::uuid, null, 'grava candidata v1');
select is(
  (select count(*) from public.jogo j join public.lista_jogos l on l.id = j.lista_id where l.bolao_id = :'bolao' and l.versao = 1),
  150::bigint,
  '150 jogos gravados'
);

-- 3) Idempotência: mesma base e hash devolve mesma lista sem evento repetido
select is(
  interno.montar_jogos(:'bolao', 'provisoria', interno.hash_base(:'bolao'), :'lista150'::jsonb),
  :'lista_v1'::uuid,
  'mesma base devolve a mesma lista'
);
select is(
  (select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo in ('jogos_montados', 'jogos_remontados')),
  1::bigint,
  'sem evento repetido na mesma base'
);

-- 4) Dois jogos de 7 com 6 dezenas em comum -> jogos_repetidos
select throws_ok(
  format($$
    select interno.montar_jogos(
      %L, 'provisoria', interno.hash_base(%L),
      jsonb_build_object(
        'formato', 'so6',
        'custo_ct', 8400,
        'sobra_ct', 81600,
        'resumo', jsonb_build_object('motivo_sobra', 'capacidade_canal'),
        'jogos', jsonb_build_array(
          jsonb_build_object('ordem', 1, 'dezenas', jsonb_build_array(1,2,3,4,5,6,7), 'custo_ct', 4200, 'origem', 'manual'),
          jsonb_build_object('ordem', 2, 'dezenas', jsonb_build_array(1,2,3,4,5,6,8), 'custo_ct', 4200, 'origem', 'manual')
        )
      )
    )
  $$, :'bolao', :'bolao'),
  'P0001', 'jogos_repetidos',
  'dois jogos de 7 com 6 dezenas em comum (§8.1)'
);

-- 5) Dois jogos de 7 com 5 dezenas em comum -> aceita (em um bolão com orçamento 8.400)
select pg_temp.bolao_fechavel(4, 4, 0, 2100) as bolao7 \gset
select interno.fechar_bolao_servico(:'bolao7');
select isnt(
  interno.montar_jogos(
    :'bolao7', 'provisoria', interno.hash_base(:'bolao7'),
    jsonb_build_object(
      'formato', 'so6',
      'custo_ct', 8400,
      'sobra_ct', 0,
      'resumo', '{}'::jsonb,
      'jogos', jsonb_build_array(
        jsonb_build_object('ordem', 1, 'dezenas', jsonb_build_array(1,2,3,4,5,6,7), 'custo_ct', 4200, 'origem', 'manual'),
        jsonb_build_object('ordem', 2, 'dezenas', jsonb_build_array(1,2,3,4,5,8,9), 'custo_ct', 4200, 'origem', 'manual')
      )
    )
  ),
  null,
  'dois jogos de 7 com 5 dezenas em comum são aceitos'
);

-- 6) Custo acima do orçamento (151 jogos = 90.600 > 90.000)
select pg_temp.lista_json_so6(151, 90600, 600) as lista151 \gset
select throws_ok(
  format($$ select interno.montar_jogos(%L, 'provisoria', interno.hash_base(%L), %L::jsonb) $$, :'bolao', :'bolao', :'lista151'),
  'P0001', 'orcamento_excedido',
  'custo acima do orçamento'
);

-- 7) Base desatualizada
select throws_ok(
  format($$ select interno.montar_jogos(%L, 'provisoria', decode(repeat('00', 32), 'hex'), %L::jsonb) $$, :'bolao', :'lista150'),
  'P0001', 'base_mudou',
  'base desatualizada'
);

-- 8) Sobra igual ao preço de um jogo (149 jogos = 89.400, sobra 600) sem motivo capacidade_canal
select pg_temp.lista_json_so6(149, 90000, 600) as lista149 \gset
select throws_ok(
  format($$ select interno.montar_jogos(%L, 'provisoria', interno.hash_base(%L), %L::jsonb) $$, :'bolao', :'bolao', :'lista149'),
  'P0001', 'sobra_invalida',
  'sobra do tamanho de um jogo não fica de fora'
);

-- 9) Base final antes de finalizar_conciliacao -> base_final_pendente
select throws_ok(
  format($$ select interno.montar_jogos(%L, 'final', interno.hash_base(%L), %L::jsonb) $$, :'bolao', :'bolao', :'lista150'),
  'P0001', 'base_final_pendente',
  'base final exige conciliacao finalizada'
);

-- 10) authenticated não executa interno.montar_jogos
select testes.entrar_como(:'organizador');
select throws_ok(
  format($$ select interno.montar_jogos(%L, 'provisoria', null, '{}'::jsonb) $$, :'bolao'),
  '42501', null,
  'authenticated não executa interno.montar_jogos'
);
select testes.sair();

-- 11) test_sweep_repede_montagem: bolão fechado sem lista é repedido; após gravar candidata, devolve 0
select pg_temp.bolao_fechavel(4, 4, 0, 600) as bolao_sweep \gset
select interno.fechar_bolao_servico(:'bolao_sweep');

-- Configura segredos de teste no Vault e testa repedir_montagens via net.http_request_queue real
select vault.create_secret('http://127.0.0.1:54321/functions/v1', 'url_funcoes', 'teste f08');
select vault.create_secret('token-teste-f08', 'token_servico', 'teste f08');

select count(*) as fila_antes from net.http_request_queue \gset
select is(interno.repedir_montagens(), 1, 'test_sweep_repede_montagem: pede montagem para 1 bolão sem lista');
select is(
  (select count(*) from net.http_request_queue) - :'fila_antes'::bigint,
  1::bigint,
  'test_sweep_repede_montagem: enfileirou 1 chamada pg_net para processar_lista'
);

select pg_temp.lista_json_so6(4, 2400, 600) as lista4 \gset
select interno.montar_jogos(:'bolao_sweep', 'provisoria', interno.hash_base(:'bolao_sweep'), :'lista4'::jsonb);
select is(interno.repedir_montagens(), 0, 'test_sweep_repede_montagem: 0 após gravar candidata com hash atual');

select * from finish();
rollback;
