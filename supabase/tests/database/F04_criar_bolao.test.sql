-- F04.2: criar_bolao, listar_concursos_disponiveis e código do convite.
begin;
\ir _apoio/F04_cenarios.psql
select plan(24);
select pg_temp.usuario('org') as org \gset
select pg_temp.usuario('sem_termos') as sem_termos \gset
select testes.aceitar_documentos(:'org');
select is(interno.prefixo_codigo('Família Souza'), 'FAMIL', 'sem acento, 5 letras');
select is(interno.prefixo_codigo('Bolão da Mega Virada'), 'BOLAO', 'só palavras ignoradas → BOLAO');
select is(interno.prefixo_codigo('Os 3 amigos'), 'AMIGO', 'pula palavras curtas e números');
select matches(interno.gerar_codigo_convite('Bolão da Firma'), '^FIRMA[2-9A-HJ-NP-Z]{4}$', 'código gerado no alfabeto sem 0/1/I/O');
select testes.entrar_como(:'org');
select ok(public.listar_concursos_disponiveis() @> jsonb_build_array(jsonb_build_object('id', :'concurso_teste', 'numero', 1)),
  'concurso de teste disponível');
select is((select (c->>'fechamento_maximo')::timestamptz from jsonb_array_elements(public.listar_concursos_disponiveis()) c
            where c->>'id' = :'concurso_teste'), '2099-12-30 20:00-03'::timestamptz, 'concurso traz o máximo do fechamento');
select public.criar_bolao('Bolão da Firma 2026', :'concurso_teste', 'floresta', 'chave-k1') as r \gset
select is((select estado from bolao where id = (:'r'::jsonb->>'bolao_id')::uuid), 'rascunho', 'nasce rascunho');
select results_eq(format('select cota_ct, total_cotas, max_por_pessoa from bolao where id = %L', :'r'::jsonb->>'bolao_id'),
  $$values (2500::bigint, 40, 4)$$, 'padrões D-14.7');
select results_eq(format('select tipo, canal_registro, modo_pix, modo_numeros, formato, cor, exige_aprovacao from bolao where id = %L', :'r'::jsonb->>'bolao_id'),
  $$values ('amigos'::text, 'loterica'::text, 'simples'::text, 'sugestoes'::text, 'so6'::text, 'floresta'::text, false)$$, 'tipo amigos, Pix simples (D-03, D-07)');
select is((select fecha_em from bolao where id = (:'r'::jsonb->>'bolao_id')::uuid), '2099-12-30 18:00-03'::timestamptz, 'fechamento padrão');
select matches(:'r'::jsonb->>'codigo', '^FIRMA[2-9A-HJ-NP-Z]{4}$', 'código FIRMA + 4');
select ok(exists(select 1 from bolao_papel where perfil_id = :'org' and papel = 'organizador' and ativo), 'papel organizador');
select is((select tipo from evento_auditoria where bolao_id = (:'r'::jsonb->>'bolao_id')::uuid order by seq limit 1), 'bolao_criado', 'evento');
select testes.entrar_servico();
select is((select dados_publicaveis from evento_auditoria where bolao_id = (:'r'::jsonb->>'bolao_id')::uuid and tipo = 'bolao_criado'),
  '{"concurso":1}'::jsonb, 'evento só com o número do concurso');
select testes.entrar_como(:'org');
select is(public.criar_bolao('Bolão da Firma 2026', :'concurso_teste', 'floresta', 'chave-k1')->>'bolao_id', :'r'::jsonb->>'bolao_id', 'idempotente');
select throws_ok(format('select public.criar_bolao(%L, %L, %L, %L)', 'Outro nome', :'concurso_teste', 'floresta', 'chave-k1'),
  'P0001', 'idempotencia_conflito', 'mesma chave com outros dados');
select throws_ok(format('select public.criar_bolao(%L, %L, %L, %L)', 'Ab', :'concurso_teste', 'ouro', 'chave-k2'), 'P0001', 'nome_bolao_invalido');
select throws_ok(format('select public.criar_bolao(%L, %L, %L, %L)', repeat('a', 41), :'concurso_teste', 'ouro', 'chave-k3'), 'P0001', 'nome_bolao_invalido');
select throws_ok(format('select public.criar_bolao(%L, %L, %L, %L)', 'Bolão X', :'concurso_teste', 'roxo', 'chave-k6'), 'P0001', 'cor_invalida');
select throws_ok(format('select public.criar_bolao(%L, %L, %L, %L)', 'Bolão X', gen_random_uuid(), 'ouro', 'chave-k7'), 'P0001', 'concurso_indisponivel');
select throws_ok(format('select public.criar_bolao(%L, %L, %L, %L)', 'Bolão X', :'concurso_teste', 'ouro', 'k'), 'P0001', 'chave_invalida', 'chave curta');
select testes.entrar_como(:'sem_termos');
select throws_ok(format('select public.criar_bolao(%L, %L, %L, %L)', 'Bolão X', :'concurso_teste', 'ouro', 'chave-k4'), 'P0001', 'aceite_pendente', 'exigir_conta_apta (F03)');
-- o gancho da F02 é chamado: troca o corpo só nesta transação
select testes.sair();
create or replace function interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid) returns void
  language plpgsql set search_path = '' as $$ begin perform interno.falhar('organizador_suspenso'); end $$;
select testes.entrar_como(:'org');
select throws_ok(format('select public.criar_bolao(%L, %L, %L, %L)', 'Bolão Y', :'concurso_teste', 'ouro', 'chave-k5'), 'P0001', 'organizador_suspenso', 'gancho de suspensão');
select testes.entrar_anonimo();
select throws_ok(format('select public.criar_bolao(%L, %L, %L, %L)', 'Bolão Z', :'concurso_teste', 'ouro', 'chave-k8'), '42501', null, 'anon não cria');
select * from finish();
rollback;
