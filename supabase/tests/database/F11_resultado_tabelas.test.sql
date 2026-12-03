-- F11.1: tabelas de resultado, confirmação (append-only) e conferência, hash e validação de faixas.
begin;
\ir _apoio/F11_cenarios.psql
select plan(12);

select has_table('public', 'resultado', 'tabela public.resultado existe');
select has_table('public', 'resultado_confirmacao', 'tabela public.resultado_confirmacao existe');
select has_table('public', 'conferencia_jogo', 'tabela public.conferencia_jogo existe');

select is(
  interno.hash_resultado(0, '{55,4,10,17,29,44}', '{}'),
  interno.hash_resultado(0, '{4,10,17,29,44,55}', '{}'),
  'hash independe da ordem das dezenas'
);

select isnt(
  interno.hash_resultado(0, '{4,10,17,29,44,55}', '{}'),
  interno.hash_resultado(9001, '{4,10,17,29,44,55}', '{}'),
  'hash muda com o concurso'
);

select lives_ok(
  $$ select interno.validar_faixas('{"sena":{"ganhadores":2,"valor_ct":58889102148,"base":"bruto"},"quina":{"ganhadores":10,"valor_ct":null,"base":"liquido"}}') $$,
  'faixas válidas com valor inteiro ou null passam'
);

select throws_ok(
  $$ select interno.validar_faixas('{"terno":{"ganhadores":1,"valor_ct":1,"base":"bruto"}}') $$,
  'P0001', 'faixas_invalidas', 'faixa desconhecida recusada'
);

select throws_ok(
  $$ select interno.validar_faixas('{"sena":{"ganhadores":-1,"valor_ct":100,"base":"bruto"}}') $$,
  'P0001', 'faixas_invalidas', 'ganhadores negativo recusado'
);

select throws_ok(
  $$ select interno.validar_faixas('{"sena":{"ganhadores":1,"valor_ct":100,"base":"estimado"}}') $$,
  'P0001', 'faixas_invalidas', 'base fora de bruto/liquido recusada'
);

-- duas versões oficiais no mesmo concurso (concurso da Virada do seed, número 0)
select throws_ok(
  $$ insert into public.resultado (concurso_id, versao, estado, origem, dezenas, conteudo_hash)
     select id, v, 'oficial', 'manual', '{1,2,3,4,5,6}', '\x00'
       from public.concurso, generate_series(1, 2) v
      where numero = 0 $$,
  '23505', null, 'no máximo um resultado oficial por concurso'
);

select throws_ok(
  $$ delete from public.resultado_confirmacao $$,
  'P0001', 'append_only', 'resultado_confirmacao é append-only no delete'
);

select ok(
  not has_table_privilege('authenticated', 'public.resultado', 'SELECT,INSERT,UPDATE,DELETE')
  and not has_table_privilege('anon', 'public.resultado', 'SELECT,INSERT,UPDATE,DELETE')
  and not has_table_privilege('authenticated', 'public.resultado_confirmacao', 'SELECT,INSERT,UPDATE,DELETE')
  and not has_table_privilege('authenticated', 'public.conferencia_jogo', 'SELECT,INSERT,UPDATE,DELETE'),
  'tabelas fechadas ao acesso direto do cliente'
);

select * from finish();
rollback;
