-- PGX-222: nenhum helper interno executável pelo cliente, preservando RLS.
begin;
select plan(13);
\ir _apoio/F02_cenarios.psql
select testes.dar_papel(:'b', :'bruno', 'participante');
insert into storage.objects (bucket_id, name)
  values ('bilhetes-publicos', :'b' || '/f17.jpg');
select is((select count(*)::int from pg_proc
  where pronamespace = 'interno'::regnamespace
    and (has_function_privilege('anon', oid, 'EXECUTE')
      or has_function_privilege('authenticated', oid, 'EXECUTE'))), 0,
  'F17: nenhum EXECUTE interno para anon/authenticated');
select testes.entrar_como(:'carlos');
select is(public.tem_papel(:'b', array['organizador']), true, 'organizador reconhecido');
select is((select count(*)::int from public.bolao where id = :'b'), 1, 'RLS preserva acesso do organizador');
select throws_ok($$select interno.tem_papel(null, array['organizador'])$$,
  '42501', null, 'cliente nao chama wrapper interno');
select testes.entrar_como(:'bruno');
select is(public.tem_papel(:'b', array['participante']), true, 'participante reconhecido');
select is((select count(*)::int from public.bolao where id = :'b'), 1, 'participante le o bolao');
select is((select count(*)::int from storage.objects
  where bucket_id = 'bilhetes-publicos' and name = :'b' || '/f17.jpg'), 1,
  'policy de Storage preserva leitura do participante');
select testes.entrar_como(:'estranho');
select is(public.tem_papel(:'b', array['organizador']), false, 'terceiro nao ganha papel');
select is((select count(*)::int from public.bolao where id = :'b'), 0, 'RLS continua ocultando bolao de terceiro');
select is((select count(*)::int from storage.objects
  where bucket_id = 'bilhetes-publicos' and name = :'b' || '/f17.jpg'), 0,
  'policy de Storage continua ocultando objeto de terceiro');
select testes.entrar_anonimo();
select throws_ok($$select public.tem_papel(null, array['organizador'])$$,
  '42501', null, 'anon nao chama RPC de papeis');
select testes.sair();
select testes.definir_claims(:'carlos');
select is(interno.tem_papel(:'b', array['organizador']), true, 'callers internos continuam compativeis');
select set_config('request.jwt.claims', '', true);
select is(interno.tem_papel(:'b', array['organizador']), false, 'sem sessao continua falso');
select * from finish();
rollback;
