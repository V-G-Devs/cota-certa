-- F02.8: evento_auditoria encadeado, append-only, com vetor de ouro (unitário). Review Focus 1–3.
begin;
select plan(36);
-- vetor de ouro (vetores/evento_auditoria_v1.json)
select is(interno.evento_canonico('00000000-0000-0000-0000-000000000001', 1, 'bolao_criado', '00000000-0000-0000-0000-0000000000a1', '2026-12-26T13:00:00Z', '{"concurso":3100}'),
  '{"ator_ref":"00000000-0000-0000-0000-0000000000a1","bolao_id":"00000000-0000-0000-0000-000000000001","dados":{"concurso":3100},"ocorrido_em":"2026-12-26T13:00:00Z","seq":1,"tipo":"bolao_criado","v":"evento-v1"}',
  'vetor 1: canônico');
select is(encode(interno.hash_evento(decode(repeat('00', 32), 'hex'), interno.evento_canonico('00000000-0000-0000-0000-000000000001', 1, 'bolao_criado', '00000000-0000-0000-0000-0000000000a1', '2026-12-26T13:00:00Z', '{"concurso":3100}')), 'hex'),
  'bbe082cea39cd2a29b5820839b0c4445222ae5fc2b3987658bff17be9263a8fd', 'vetor 1: hash');
select is(encode(interno.hash_evento(decode('bbe082cea39cd2a29b5820839b0c4445222ae5fc2b3987658bff17be9263a8fd', 'hex'), interno.evento_canonico('00000000-0000-0000-0000-000000000001', 2, 'bolao_publicado', null, '2026-12-26T13:05:00Z', '{"total_cotas":40,"config_versao":1}')), 'hex'),
  'd0a4f9d87974a739ddbf9600450ed4eaa9ff6935a9c56846f06d0ac4b5d474a1', 'vetor 2: hash');
select is(interno.evento_canonico('00000000-0000-0000-0000-000000000001', 1, 'x', null, '2026-12-26T10:00:00.789-03:00', '{}'),
  '{"ator_ref":null,"bolao_id":"00000000-0000-0000-0000-000000000001","dados":{},"ocorrido_em":"2026-12-26T13:00:00Z","seq":1,"tipo":"x","v":"evento-v1"}',
  'ocorrido_em em UTC, ao segundo');
select is(interno.evento_canonico('00000000-0000-0000-0000-000000000001', 1, 'x', 'AAAAAAAA-0000-0000-0000-0000000000A1', '2026-12-26T13:00:00Z', '{"b":1,"aa":2}') ~ '"ator_ref":"aaaaaaaa-0000-0000-0000-0000000000a1".*"dados":\{"aa":2,"b":1\}', true,
  'Review Focus 1: uuid minúsculo e dados em ordem JCS');
-- gravação encadeada
\ir _apoio/F02_cenarios.psql
select is(public.registrar_evento(:'b', 'bolao_criado', :'carlos', '{"concurso":3100}'), 1::bigint);
select is(public.registrar_evento(:'b', 'bolao_publicado', null, '{"total_cotas":40}'), 2::bigint);
select is(public.registrar_evento(:'b', 'cota_reservada', :'carlos', '{"cotas":[1,2]}'), 3::bigint);
select is((select hash_anterior from public.evento_auditoria where bolao_id = :'b' and seq = 1), decode(repeat('00', 32), 'hex'), 'primeiro evento encadeia em 32 bytes zero');
select is((select hash_anterior from public.evento_auditoria where bolao_id = :'b' and seq = 2), (select hash from public.evento_auditoria where bolao_id = :'b' and seq = 1));
select is((select hash from public.evento_auditoria where bolao_id = :'b' and seq = 2),
  (select interno.hash_evento(hash_anterior, interno.evento_canonico(bolao_id, seq, tipo, ator_ref, ocorrido_em, dados_publicaveis)) from public.evento_auditoria where bolao_id = :'b' and seq = 2),
  'hash gravado = sha256(anterior || canônico)');
select is((select ocorrido_em from public.evento_auditoria where bolao_id = :'b' and seq = 1), date_trunc('second', now()), 'ocorrido_em truncado ao segundo');
select is(interno.primeira_quebra_cadeia(:'b'), null::bigint, 'cadeia íntegra');
select public.registrar_evento(:'b', 'valor_inteiro_escrito_com_fracao', null, '{"x":1.0,"y":[10.00]}') as seq_frac \gset
select is((select dados_publicaveis::text from public.evento_auditoria where bolao_id = :'b' and seq = :seq_frac), '{"x": 1, "y": [10]}',
  'revisão final: dados_publicaveis gravado na forma canônica (1.0 vira 1), igual ao que entra no hash');
select is(interno.primeira_quebra_cadeia(:'b'), null::bigint, 'cadeia íntegra com número escrito com fração');
select testes.criar_bolao(:'bruno', 'aberto', 'Outro bolão') as b2 \gset
select is(public.registrar_evento(:'b2', 'bolao_criado', :'bruno', '{}'), 1::bigint, 'seq é por bolão');
select is(interno.primeira_quebra_cadeia(:'b2'), null::bigint, 'cadeia de um evento íntegra');
-- erros
select throws_ok($$ select public.registrar_evento('00000000-0000-0000-0000-00000000dead', 'x', null, '{}') $$, 'P0001', 'bolao_inexistente');
select throws_ok(format($$ select public.registrar_evento(%L, 'x', null, '{"participante":{"telefone":"+5569"}}') $$, :'b'), 'P0001', 'dados_pessoais_no_evento', 'Review Focus 3: telefone aninhado');
select throws_ok(format($$ select public.registrar_evento(%L, 'x', null, '{"lista":[{"a":1},{"cpf":"1"}]}') $$, :'b'), 'P0001', 'dados_pessoais_no_evento', 'Review Focus 3: cpf dentro de array');
select throws_ok(format($$ select public.registrar_evento(%L, 'x', null, '{"nome":"Ana"}') $$, :'b'), 'P0001', 'dados_pessoais_no_evento', 'Review Focus 3: nome');
select throws_ok(format($$ select public.registrar_evento(%L, 'x', null, '{"a":{"b":{"chave_pix":"x"}}}') $$, :'b'), 'P0001', 'dados_pessoais_no_evento', 'Review Focus 3: chave_pix profunda');
select throws_ok(format($$ select public.registrar_evento(%L, 'x', null, '{"Email":"x"}') $$, :'b'), 'P0001', 'dados_pessoais_no_evento', 'Review Focus 3: email sem diferenciar maiúsculas');
select throws_ok(format($$ select public.registrar_evento(%L, 'x', null, '{"nome_completo":"x"}') $$, :'b'), 'P0001', 'dados_pessoais_no_evento', 'Review Focus 3: nome_completo');
select lives_ok(format($$ select public.registrar_evento(%L, 'ok', null, '{"nome_do_bolao_alterado":true,"cotas":3}') $$, :'b'), 'chave que só contém "nome" não é recusada');
select throws_ok(format($$ select public.registrar_evento(%L, 'x', null, '{"valor":1.5}') $$, :'b'), 'P0001', 'jcs_valor_invalido', 'Review Focus 2: decimal');
select throws_ok(format($$ select public.registrar_evento(%L, 'Tipo Ruim', null, '{}') $$, :'b'), '23514', null, 'tipo em snake_case');
select is((select max(seq) from public.evento_auditoria where bolao_id = :'b'), 5::bigint, 'erros não consomem seq');
-- imutável mesmo para o dono
select throws_ok(format($$ update public.evento_auditoria set tipo = 'adulterado' where bolao_id = %L $$, :'b'), 'P0001', 'auditoria_imutavel');
select throws_ok(format($$ delete from public.evento_auditoria where bolao_id = %L $$, :'b'), 'P0001', 'auditoria_imutavel');
select throws_ok($$ truncate public.evento_auditoria cascade $$, 'P0001', 'auditoria_imutavel', 'truncate barrado');
select throws_ok(format($$ delete from public.bolao where id = %L $$, :'b'), '23503', null, 'bolão com eventos não se apaga');
-- privilégios
select ok(not has_table_privilege('service_role', 'public.evento_auditoria', 'INSERT') and not has_table_privilege('service_role', 'public.evento_auditoria', 'UPDATE')
  and not has_table_privilege('service_role', 'public.evento_auditoria', 'DELETE') and not has_table_privilege('service_role', 'public.evento_auditoria', 'TRUNCATE'), 'service_role sem escrita');
select ok(not has_function_privilege('authenticated', 'public.registrar_evento(uuid,text,uuid,jsonb)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.registrar_evento(uuid,text,uuid,jsonb)', 'EXECUTE'), 'registrar_evento fechada ao cliente');
select ok(prosecdef and proconfig @> array['search_path=""'], 'registrar_evento definer com search_path vazio') from pg_proc where oid = 'public.registrar_evento(uuid,text,uuid,jsonb)'::regprocedure;
select testes.entrar_servico();
select throws_ok($$ update public.evento_auditoria set tipo = 'x' $$, '42501');
select testes.sair();
select * from finish();
rollback;
