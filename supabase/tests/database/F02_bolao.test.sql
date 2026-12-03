-- F02.6: tabelas bolao e bolao_papel com RLS por associação (unitário). Review Focus 4.
begin;
select plan(29);
\ir _apoio/F02_cenarios.psql
-- asserções do plano
select testes.dar_papel(:'b', :'bruno', 'participante');
select testes.entrar_como(:'bruno');
select is((select count(*) from public.bolao)::int, 1, 'participante vê o bolão');
select throws_ok($$ select semente_cifrada from public.bolao $$, '42501', null, 'Review Focus 4: semente_cifrada não é legível');
select is((select count(*) from public.bolao_papel)::int, 1, 'participante vê só o próprio papel');
select throws_ok($$ update public.bolao set nome = 'Outro nome' $$, '42501');
select testes.entrar_como(:'estranho');
select is((select count(*) from public.bolao)::int, 0, 'quem não participa não vê');
select testes.sair();
select testes.dar_papel(:'b', :'bruno', 'coorganizador');
select throws_ok(format($$ select testes.dar_papel(%L, %L, 'coorganizador') $$, :'b', :'estranho'), '23505', null, 'no máximo um co-organizador ativo (D-13.7)');
select throws_ok($$ insert into public.bolao (organizador_id, concurso_id, nome) select id, (select id from public.concurso where modalidade = 'megasena' and numero = 0), 'AB' from public.perfil limit 1 $$, '23514', null, 'nome com menos de 3 caracteres');
-- estrutura
select has_table('public'::name, 'bolao'::name);
select has_table('public'::name, 'bolao_papel'::name);
select ok((select relrowsecurity from pg_class where oid = 'public.bolao'::regclass)
  and (select relrowsecurity from pg_class where oid = 'public.bolao_papel'::regclass), 'RLS ligada nas duas');
select col_is_pk('public', 'bolao_papel', array['bolao_id','perfil_id','papel'], 'PK (bolao_id, perfil_id, papel)');
select col_default_is('public', 'bolao', 'estado', 'rascunho'::text, 'bolão nasce em rascunho');
select col_default_is('public', 'bolao', 'tipo', 'amigos'::text, 'tipo padrão amigos');
select throws_ok(format($$ update public.bolao set nome = repeat('x', 41) where id = %L $$, :'b'), '23514', null, 'nome com mais de 40 caracteres');
select throws_ok(format($$ update public.bolao set estado = 'pausado' where id = %L $$, :'b'), '23514', null, 'estado fora da lista');
select throws_ok(format($$ update public.bolao set tipo = 'empresa' where id = %L $$, :'b'), '23514', null, 'tipo fora da lista');
select throws_ok(format($$ update public.bolao set cota_ct = 0 where id = %L $$, :'b'), '23514', null, 'cota_ct > 0');
select throws_ok(format($$ update public.bolao set max_por_pessoa = 41 where id = %L $$, :'b'), '23514', null, 'max_por_pessoa <= total_cotas');
select throws_ok(format($$ update public.bolao set config_versao_id = null where id = %L $$, :'b'), '23514', null, 'fora de rascunho exige versão congelada');
select throws_ok(format($$ update public.bolao set compromisso_semente = '\x00'::bytea where id = %L $$, :'b'), '23514', null, 'compromisso da semente com 32 bytes');
select throws_ok(format($$ insert into public.bolao_papel (bolao_id, perfil_id, papel) values (%L, %L, 'co_organizador') $$, :'b', :'ana'), '23514', null, 'papel coorganizador sem sublinhado');
select throws_ok(format($$ select testes.dar_papel(%L, %L, 'organizador') $$, :'b', :'ana'), '23505', null, 'um organizador ativo por bolão');
select lives_ok(format($$ select testes.dar_papel(%L, %L, 'coorganizador', false); select testes.dar_papel(%L, %L, 'coorganizador') $$, :'b', :'bruno', :'b', :'ana'), 'troca de co-organizador: inativo não conta');
select throws_ok(format($$ delete from public.perfil where id = %L $$, :'carlos'), '23503', null, 'perfil com bolão não se apaga (restrict)');
update public.bolao set atualizado_em = '2000-01-01' where id = :'b';
select ok((select atualizado_em > '2000-01-01' from public.bolao where id = :'b'), 'trigger grava atualizado_em');
-- privilégios
select ok(not has_column_privilege('authenticated', 'public.bolao', 'semente_cifrada', 'SELECT'), 'Review Focus 4: sem privilégio de coluna na semente');
select ok(has_column_privilege('authenticated', 'public.bolao', 'compromisso_semente', 'SELECT'), 'compromisso é legível pelo membro');
select ok(not has_table_privilege('anon', 'public.bolao', 'SELECT') and not has_table_privilege('anon', 'public.bolao_papel', 'SELECT'), 'anon não lê bolão nem papéis');
select is((select count(*) from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename in ('bolao','bolao_papel'))::int, 0, 'fora do Realtime');
select * from finish();
rollback;
