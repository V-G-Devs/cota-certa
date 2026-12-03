-- F10.6: jogos_sem_foto, ler_cobertura_fotos, cobrar_fotos_organizador e avisar_fotos_faltantes.
begin;
set local cota.ambiente = 'teste';
\ir _apoio/F10_cenarios.psql
select plan(13);

set local cota.agora = '2026-12-31 12:10:00-03';
select testes.entrar_como(:'participante_pago');
select is(public.cobrar_fotos_organizador(:'bolao')->>'cobrado', 'true', 'participante pago cobra');
select is(public.cobrar_fotos_organizador(:'bolao')->>'cobrado', 'false', 'Review Focus 5: uma vez por hora');
select testes.sair();

select is(
  (select ator_ref from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'fotos_cobradas'),
  null, 'Review Focus 5: não expõe quem cobrou');

select is(
  (select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'fotos_cobradas'
     and destinatario_id in (:'organizador', :'coorganizador')),
  2::bigint, 'aviso à organização pela F14.1');

select testes.entrar_como(:'participante_fora_do_jogo');
select throws_ok(
  format($$ select public.cobrar_fotos_organizador(%L) $$, :'bolao'),
  'P0001', 'sem_permissao', 'só cota elegível');

select testes.entrar_como(:'coorganizador');
select is(public.cobrar_fotos_organizador(:'bolao')->>'cobrado', 'true', 'co-organizador cobra');

-- bolão 2 com todos os jogos cobertos
select throws_ok(
  format($$ select public.cobrar_fotos_organizador(%L) $$, :'bolao2'),
  'P0001', 'fotos_completas', 'sem falta');

select testes.sair();
select is(interno.avisar_fotos_faltantes(), 1, 'aviso a partir das 12:00 ao organizador');
select is(interno.avisar_fotos_faltantes(), 0, 'não repete aviso automático na mesma hora');

set local cota.agora = '2026-12-31 13:05:00-03';
select is(interno.avisar_fotos_faltantes(), 1, 'aviso da hora seguinte');
select is(
  (select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'fotos_faltantes_avisado'
     and dados_publicaveis->>'destino' = 'coorganizador'),
  1::bigint, 'escala ao co-organizador uma hora depois');
select is(
  (select count(*) from public.notificacao where destinatario_id = :'coorganizador' and tipo = 'fotos_cobradas'
     and referencia like 'bolao:' || :'bolao' || ':fotos:2026123113'),
  1::bigint, 'co-organizador recebe o aviso da escalada');
select is(
  (select count(*) from cron.job where jobname = 'avisar_fotos_faltantes' and command ~* '(bearer|token_servico|eyJ)'),
  0::bigint, 'job avisar_fotos_faltantes sem segredo');

select * from finish();
rollback;
