-- F04.3: editar_rascunho, chave Pix versão 1 e validações de horário (Review Focus 1 e 5).
begin;
\ir _apoio/F04_cenarios.psql
select plan(47);
select pg_temp.usuario('org') as org \gset
select pg_temp.usuario('outro') as outro \gset
select testes.aceitar_documentos(:'org');
-- normalização (Review Focus 5: espaços, pontos e traços)
select is(interno.normalizar_chave_pix('celular', '(11) 98765-4321'), '+5511987654321', 'celular normalizado');
select is(interno.normalizar_chave_pix('celular', '+55 11 98765 4321'), '+5511987654321', 'celular com +55 e espaços');
select is(interno.normalizar_chave_pix('cpf', ' 529.982.247-25 '), '52998224725', 'CPF normalizado');
select is(interno.normalizar_chave_pix('cnpj', '11.222.333/0001-81'), '11222333000181', 'CNPJ normalizado (item 33)');
select is(interno.normalizar_chave_pix('email', ' Carlos@Exemplo.com '), 'carlos@exemplo.com', 'e-mail minúsculo');
select is(interno.normalizar_chave_pix('aleatoria', '123E4567-E89B-12D3-A456-426614174000'), '123e4567-e89b-12d3-a456-426614174000', 'aleatória minúscula');
select throws_ok($$ select interno.normalizar_chave_pix('cnpj', '11.222.333/0001-82') $$, 'P0001', 'chave_pix_invalida', 'CNPJ com DV errado');
select throws_ok($$ select interno.normalizar_chave_pix('cpf', '111.111.111-11') $$, 'P0001', 'chave_pix_invalida', 'CPF repetido');
select throws_ok($$ select interno.normalizar_chave_pix('celular', '(11) 8765-4321') $$, 'P0001', 'chave_pix_invalida', 'celular sem o 9');
select throws_ok($$ select interno.normalizar_chave_pix('email', 'sem-arroba') $$, 'P0001', 'chave_pix_invalida', 'e-mail sem @');
select throws_ok($$ select interno.normalizar_chave_pix('aleatoria', 'abc') $$, 'P0001', 'chave_pix_invalida', 'aleatória fora do formato');
select throws_ok($$ select interno.normalizar_chave_pix('boleto', 'x') $$, 'P0001', 'chave_pix_invalida', 'tipo desconhecido');
-- máscaras
select is(public.mascarar_chave_pix('cnpj', '11222333000181'), '**.222.333/0001-**', 'máscara CNPJ');
select is(public.mascarar_chave_pix('celular', '+5511987654321'), '(11) *****-4321', 'máscara celular');
select is(public.mascarar_chave_pix('email', 'carlos@exemplo.com'), 'c***@exemplo.com', 'máscara e-mail');
select is(public.mascarar_chave_pix('aleatoria', '123e4567-e89b-12d3-a456-426614174000'), '123e…4000', 'máscara aleatória');
select testes.entrar_como(:'org');
select (public.criar_bolao('Bolão da Firma', :'concurso_teste', 'ouro', 'chave-edit-1')->>'bolao_id') as b \gset
select is(public.editar_rascunho(:'b', '{}')->>'passo_rascunho', 'cotas', 'sem chave, reabre em B02');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"cota_ct":99}'), 'P0001', 'cota_invalida');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"cota_ct":"25"}'), 'P0001', 'cota_invalida', 'cota em texto');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"total_cotas":101}'), 'P0001', 'total_cotas_invalido');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"max_por_pessoa":41}'), 'P0001', 'max_por_pessoa_invalido');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"cota_ct":100,"total_cotas":5}'), 'P0001', 'arrecadacao_insuficiente');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"x":1}'), 'P0001', 'campo_desconhecido');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"formato":"gigante"}'), 'P0001', 'campo_invalido');
select is((public.editar_rascunho(:'b', '{"cota_ct":1000,"total_cotas":20,"max_por_pessoa":2,"formato":"equilibrado","modo_numeros":"surpresinha"}')->>'cota_ct')::int,
  1000, 'edita cotas e formato juntos');
-- Review Focus 1: o máximo (20:00 de Brasília) vale em qualquer fuso de sessão
set local timezone = 'UTC';
select lives_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"fecha_em":"2099-12-30T23:00:00Z"}'), 'RF1: 20:00 de Brasília escrito em UTC é aceito');
select lives_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"fecha_em":"2099-12-30T20:00:00-03:00"}'), 'RF1: 20:00 aceito');
select is((select selo_limite_em from bolao where id = :'b'), '2099-12-31 00:00-03'::timestamptz, 'selo = +4 h');
select is((select conciliacao_ate from bolao where id = :'b'), '2099-12-30 22:00-03'::timestamptz, 'conciliação = +2 h');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"fecha_em":"2099-12-30T20:01:00-03:00"}'), 'P0001', 'fechamento_apos_maximo', 'RF1: 20:01 recusado');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"fecha_em":"2099-12-30T23:01:00Z"}'), 'P0001', 'fechamento_apos_maximo', 'RF1: 20:01 em UTC recusado');
reset timezone;
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"fecha_em":"2000-01-01T00:00:00-03:00"}'), 'P0001', 'fechamento_no_passado');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"fecha_em":"amanhã"}'), 'P0001', 'campo_invalido');
-- configuração de teste com abertura das lotéricas às 00:00 de 31/12: selo às 00:00 não cabe
select pg_temp.publicar_config_teste(jsonb_build_object('abertura_lotericas', '2099-12-31T00:00:00-03:00'));
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"fecha_em":"2099-12-30T20:00:00-03:00"}'), 'P0001', 'selo_apos_abertura_lotericas');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"chave_pix_tipo":"cpf","chave_pix":"529.982.247-26","nome_recebedor":"Carlos A. Silva"}'), 'P0001', 'chave_pix_invalida');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"chave_pix_tipo":"cpf","chave_pix":"529.982.247-25","nome_recebedor":"C"}'), 'P0001', 'nome_recebedor_invalido');
select public.editar_rascunho(:'b', '{"chave_pix_tipo":"cpf","chave_pix":"529.982.247-25","nome_recebedor":"Carlos A. Silva"}') as proj \gset
select is(:'proj'::jsonb->'chave_pix'->>'mascara', '***.982.247-**', 'máscara CPF');
select is(:'proj'::jsonb->>'passo_rascunho', 'combinados', 'com chave, reabre em B05');
select ok(:'proj'::text !~ '52998224725', 'RF5: projeção não traz a chave em claro');
-- trocar a chave no rascunho regrava a versão 1 (nunca duas linhas)
select public.editar_rascunho(:'b', '{"chave_pix_tipo":"celular","chave_pix":"(11) 98765-4321","nome_recebedor":"Carlos A. Silva"}') as proj2 \gset
select is(:'proj2'::jsonb->'chave_pix'->>'mascara', '(11) *****-4321', 'troca a chave do rascunho');
select is((select count(*)::int from evento_auditoria where bolao_id = :'b' and tipo = 'chave_pix_definida'), 2, 'evento a cada definição');
select testes.entrar_servico();
select ok((select bool_and(dados_publicaveis::text !~ '52998224725|987654321') from evento_auditoria where bolao_id = :'b'), 'RF5: evento sem a chave em claro');
select testes.entrar_como(:'org');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"modo_pix":"automatico"}'), 'P0001', 'modo_pix_indisponivel');
select testes.entrar_como(:'outro');
select throws_ok(format('select public.editar_rascunho(%L, %L)', :'b', '{"nome":"Outro nome"}'), 'P0001', 'sem_permissao');
select testes.entrar_servico();
select is((select count(*)::int from chave_pix_historico where bolao_id = :'b'), 1, 'uma linha, versão 1');
select ok(position('987654321' in encode((select chave_cifrada from chave_pix_historico where bolao_id = :'b'), 'escape')) = 0, 'RF5: gravada cifrada');
select is(interno.decifrar_chave_pix((select chave_cifrada from chave_pix_historico where bolao_id = :'b')), '+5511987654321', 'decifra a normalizada');
select * from finish();
rollback;
