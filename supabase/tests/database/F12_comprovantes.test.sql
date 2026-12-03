begin;
\ir _apoio/F12_cenarios.psql
select plan(5);

select testes.bolao_rateavel(3) as bolao \gset
select organizador_id as org from public.bolao where id = :'bolao' \gset
select testes.perfil('bia') as bia \gset
select lives_ok(format('select interno.autorizar_comprovante_premio(%L,%L,%L)',
  :'bolao', :'org', 'comprovante_resgate'), 'organizador pode anexar comprovante de resgate');
select throws_ok(format('select interno.autorizar_comprovante_premio(%L,%L,%L)',
  :'bolao', :'bia', 'comprovante_repasse'), 'P0001', 'sem_permissao', 'participante não envia comprovante de repasse');

select testes.arquivo_premio(:'bolao', 'comprovante_resgate') as resgate \gset
select testes.arquivo_premio(:'bolao', 'comprovante_repasse') as repasse \gset
select testes.entrar_como(:'bia');
select is((select count(*) from public.arquivo where id = :'resgate'),
  1::bigint, 'resgate pode ser consultado pelo grupo');
select is((select count(*) from public.arquivo where id = :'repasse'),
  0::bigint, 'repasse sem destinatário só é visível ao organizador');
select testes.sair();
select is((select count(*) from storage.buckets
  where id in ('comprovantes-resgate', 'comprovantes-repasse') and not public), 2::bigint,
  'comprovantes em buckets privados');

select * from finish();
rollback;



