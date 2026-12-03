-- F08.3: fechar_bolao no horário com entrada_hash, prazos de 2 h e 4 h, papéis e idempotência.
begin;
\ir _apoio/F08_cenarios.psql
select plan(12);

select pg_temp.bolao_fechavel(40, 34, 2, 2500) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select perfil_id as coorganizador from public.bolao_papel where bolao_id = :'bolao' and papel = 'coorganizador' and ativo limit 1 \gset
select perfil_id as participante from public.bolao_papel where bolao_id = :'bolao' and papel = 'participante' and ativo limit 1 \gset

set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 17:59:59-03';

select testes.entrar_como(:'organizador');
select throws_ok(
  format($$ select public.fechar_bolao(%L) $$, :'bolao'),
  'P0001', 'fechamento_antes_do_horario',
  'sem fechamento antecipado (D-14.2)'
);

set local cota.agora = '2026-12-30 18:00:00-03';
select testes.entrar_como(:'participante');
select throws_ok(
  format($$ select public.fechar_bolao(%L) $$, :'bolao'),
  'P0001', 'sem_permissao',
  'participante não fecha'
);

select testes.entrar_como(:'coorganizador');
select throws_ok(
  format($$ select public.fechar_bolao(%L) $$, :'bolao'),
  'P0001', 'sem_permissao',
  'co-organizador não fecha'
);

select testes.entrar_como(:'organizador');
select is((public.fechar_bolao(:'bolao')).estado, 'fechado', 'aberto -> fechado');
select is(
  (select conciliacao_ate from public.bolao where id = :'bolao'),
  '2026-12-30 20:00:00-03'::timestamptz,
  'conciliacao_ate = fecha_em + 2 h (D-01)'
);
select is(
  (select selo_limite_em from public.bolao where id = :'bolao'),
  '2026-12-30 22:00:00-03'::timestamptz,
  'selo_limite_em = fecha_em + 4 h (D-13.2)'
);

select testes.sair();
select is(
  (select entrada_hash from public.fechamento where bolao_id = :'bolao'),
  extensions.digest(convert_to((select entrada_canonica from public.fechamento where bolao_id = :'bolao'), 'UTF8'), 'sha256'),
  'entrada_hash = SHA-256 da entrada canônica'
);
select is(
  (select algoritmo_versao from public.fechamento where bolao_id = :'bolao'),
  'montagem-v1',
  'algoritmo_versao = montagem-v1'
);
select is(
  (select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'bolao_fechado'),
  1::bigint,
  'um evento bolao_fechado'
);

select testes.entrar_como(:'organizador');
select lives_ok(
  format($$ select public.fechar_bolao(%L) $$, :'bolao'),
  'repetição devolve a linha sem erro'
);
select testes.sair();
select is(
  (select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'bolao_fechado'),
  1::bigint,
  'repetição não duplica evento bolao_fechado'
);
select ok(
  (select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'bolao_fechado') > 0
  and (select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'conciliacao_aberta') = 1,
  'avisos bolao_fechado e conciliacao_aberta enfileirados pela F14.1 sem repetir'
);

select * from finish();
rollback;
