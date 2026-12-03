-- F10 (revisão): objetos órfãos no Storage. URL assinada emitida e nunca publicada (ou publicação
-- que caiu no meio) deixa objeto sem linha em `arquivo`. Depois de 24 h (a URL de envio expira em
-- 2 h), `interno.uploads_orfaos` os lista para a Edge `limpar_orfaos` apagar pela API do Storage.
begin;
set local cota.ambiente = 'teste';
\ir _apoio/F10_cenarios.psql
select plan(10);

set local cota.agora = '2026-12-31 12:00:00-03';

-- O cenário cria objetos com o relógio real; aqui eles passam a ser recentes no relógio do teste.
update storage.objects set created_at = '2026-12-31 11:30:00-03' where created_at > '2026-12-31 11:30:00-03'::timestamptz - interval '60 days';

insert into storage.buckets (id, name, public) values ('outro-bucket', 'outro-bucket', false);
insert into storage.objects (bucket_id, name, created_at) values
  ('bilhetes-originais', :'bolao' || '/orfao-velho.jpg',   '2026-12-30 11:00:00-03'),
  ('bilhetes-publicos',  :'bolao' || '/borrada-velha.jpg', '2026-12-30 10:00:00-03'),
  ('bilhetes-originais', :'bolao' || '/orfao-novo.jpg',    '2026-12-31 11:00:00-03'),
  ('bilhetes-originais', :'bolao' || '/registrado.jpg',    '2026-12-29 12:00:00-03'),
  ('outro-bucket',       :'bolao' || '/alheio.jpg',        '2026-12-01 12:00:00-03');
insert into public.arquivo (bolao_id, categoria, bucket, storage_key, mime, bytes, hash, enviado_por)
values (:'bolao', 'bilhete_original', 'bilhetes-originais', :'bolao' || '/registrado.jpg', 'image/jpeg', 10,
        decode(repeat('ab', 32), 'hex'), :'organizador');

select is(
  (select array_agg(bucket || ':' || split_part(caminho, '/', 2) order by caminho)
     from interno.uploads_orfaos(interval '24 hours', 100)),
  array['bilhetes-publicos:borrada-velha.jpg', 'bilhetes-originais:orfao-velho.jpg'],
  'lista só objetos dos buckets de bilhete, sem arquivo e com mais de 24 h');
select is((select count(*) from interno.uploads_orfaos(interval '24 hours', 1)), 1::bigint, 'respeita o limite do lote');
select is((select caminho from interno.uploads_orfaos(interval '24 hours', 1)), :'bolao' || '/borrada-velha.jpg',
  'o mais antigo sai primeiro');
select is((select count(*) from interno.uploads_orfaos(interval '30 minutes', 100)), 3::bigint,
  'prazo menor inclui o órfão recente; o registrado nunca entra');

-- Disparo: só chama a Edge quando há órfão, sem segredo no texto do job.
do $$
begin
  if not exists (select 1 from vault.secrets where name = 'url_funcoes') then
    perform vault.create_secret('http://exemplo.invalid/functions/v1', 'url_funcoes');
  end if;
  if not exists (select 1 from vault.secrets where name = 'token_servico') then
    perform vault.create_secret('token-de-teste', 'token_servico');
  end if;
end $$;
select isnt(interno.disparar_limpeza_orfaos(), null, 'com órfão vencido: dispara a Edge limpar_orfaos');
select is((select url from net.http_request_queue order by id desc limit 1) ~ '/limpar_orfaos$', true,
  'pedido vai para /limpar_orfaos');
set local cota.agora = '2026-12-30 12:00:00-03';
select is(interno.disparar_limpeza_orfaos(), null, 'sem órfão vencido: não chama a Edge');

select is((select count(*) from cron.job where jobname = 'limpar_orfaos'
             and command = 'select interno.disparar_limpeza_orfaos()'), 1::bigint, 'job pg_cron limpar_orfaos agendado');
select ok(not has_function_privilege('authenticated', 'interno.uploads_orfaos(interval, int)', 'execute')
  and not has_function_privilege('authenticated', 'interno.disparar_limpeza_orfaos()', 'execute')
  and has_function_privilege('service_role', 'interno.uploads_orfaos(interval, int)', 'execute'),
  'só service_role lista e dispara');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'interno' and p.proname in ('uploads_orfaos', 'disparar_limpeza_orfaos')
              and p.proconfig @> array['search_path=""']),
  2::bigint, 'search_path vazio');

select * from finish();
rollback;
