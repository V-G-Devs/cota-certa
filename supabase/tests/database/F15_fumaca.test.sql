-- F15 (fumaça): depois de `supabase db reset`, a trilha da equipe existe e o básico responde.
begin;
select plan(14);
-- F15.1: equipe
select has_table('public', 'auditoria_equipe', 'auditoria_equipe existe');
select has_function('public', 'operador_sql', array['text']);
select has_function('interno', 'conceder_papel_equipe', array['uuid','text[]','text','text']);
select has_function('interno', 'revogar_papel_equipe', array['uuid','text','text']);
select has_function('interno', 'exigir_sem_conflito', array['uuid','uuid']);
\ir _apoio/F15_cenarios.psql
select lives_ok(format($$ select interno.conceder_papel_equipe(%L, array['auditoria'], 'eq_gava', 'fumaça') $$, :'gava'), 'bootstrap concede');
select ok(interno.registrar_auditoria_equipe(:'gava', 'auditoria', 'fumaca', 'teste', null, null, 'ok') > 0, 'trilha grava');
select is(interno.primeira_quebra_auditoria_equipe(), null::bigint, 'trilha íntegra');
-- F15.2: ocorrência
select has_table('public'::name, t::name) from unnest(array['ocorrencia', 'ocorrencia_privado', 'ocorrencia_decisao']) t;
select has_function('interno', 'abrir_ocorrencia_sistema', array['uuid','text','text','jsonb']);
select matches(public.gerar_protocolo(), '^OC-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$', 'gera protocolo');
select isnt(interno.abrir_ocorrencia_sistema(:'b', 'alerta_montado', 'alta', '{}'::jsonb), null, 'sistema abre ocorrência');
select * from finish();
rollback;
