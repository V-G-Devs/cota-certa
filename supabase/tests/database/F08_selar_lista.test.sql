-- F08.8: selar_lista manual, validações, idempotência (test_selo_repetido_nao_duplica),
-- passe_ligado_sem_suporte, zero jogos (D-13.3) e vetor de ouro C028-3EBE.
begin;
\ir _apoio/F08_cenarios.psql
select plan(15);

-- Cenário principal: 36 pagas (90.000 ct), 2 informadas
select pg_temp.bolao_fechavel(38, 36, 2, 2500) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select perfil_id as coorganizador from public.bolao_papel where bolao_id = :'bolao' and papel = 'coorganizador' and ativo limit 1 \gset

set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao');

-- Grava candidata provisória v1
select pg_temp.lista_json_so6(150, 90000, 600) as lista150 \gset
select interno.montar_jogos(:'bolao', 'provisoria', interno.hash_base(:'bolao'), :'lista150'::jsonb) as lista_prov \gset

-- 1) Sem selo durante as 2 h
set local cota.agora = '2026-12-30 19:00:00-03';
select testes.entrar_como(:'organizador');
select throws_ok(
  format($$ select public.selar_lista(%L, %L) $$, :'bolao', :'lista_prov'),
  'P0001', 'conciliacao_em_andamento',
  'sem selo durante as 2 h'
);

-- Finaliza às 20:00 e grava lista final v2 (150 jogos)
select testes.sair();
set local cota.agora = '2026-12-30 20:00:00-03';
select interno.finalizar_conciliacao(:'bolao');
select interno.montar_jogos(
  :'bolao', 'final', (select base_final_hash from public.fechamento where bolao_id = :'bolao'), :'lista150'::jsonb
) as lista_final \gset

-- 2) Candidata antiga (v1 provisória) -> candidata_desatualizada (Review Focus 4)
set local cota.agora = '2026-12-30 20:04:00-03';
select testes.entrar_como(:'organizador');
select throws_ok(
  format($$ select public.selar_lista(%L, %L) $$, :'bolao', :'lista_prov'),
  'P0001', 'candidata_desatualizada',
  'candidata antiga recusa com candidata_desatualizada'
);

-- 3) Co-organizador não sela
select testes.entrar_como(:'coorganizador');
select throws_ok(
  format($$ select public.selar_lista(%L, %L) $$, :'bolao', :'lista_final'),
  'P0001', 'sem_permissao',
  'co-organizador não sela'
);

-- 4..9) Organizador sela manualmente às 20:04 BRT (= 23:04 UTC)
select testes.entrar_como(:'organizador');
select is(public.selar_lista(:'bolao', :'lista_final') ->> 'origem', 'manual', 'selo manual');

select testes.sair();
select is((select estado from public.bolao where id = :'bolao'), 'montado', 'fechado -> montado (D-02)');
select is(
  (select hash from public.lista_jogos where id = :'lista_final'),
  extensions.digest(convert_to((select lista_canonica from public.lista_jogos where id = :'lista_final'), 'UTF8'), 'sha256'),
  'hash = SHA-256 do canônico'
);
select is(
  (select selada_em from public.lista_jogos where id = :'lista_final'),
  '2026-12-30 23:04:00+00'::timestamptz,
  'selada_em em segundos UTC'
);
select isnt((select semente_revelada from public.lista_jogos where id = :'lista_final'), null, 'semente revelada');

-- 10..11) Review Focus 1: repetição não duplica hash nem evento
select encode(hash, 'hex') as hash_selado from public.lista_jogos where id = :'lista_final' \gset
select testes.entrar_como(:'organizador');
select is(
  public.selar_lista(:'bolao', :'lista_final') ->> 'hash',
  :'hash_selado',
  'test_selo_repetido_nao_duplica: mesmo hash'
);
select testes.sair();
select is(
  (select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'lista_selada'),
  1::bigint,
  'test_selo_repetido_nao_duplica: um evento lista_selada'
);
select is(
  interno.recurso_ligado(:'bolao', 'passe_ligado'),
  false,
  'Virada 2026 com Passe desligado em config_loteria.flags (D-08)'
);
select ok(
  (select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'jogos_selados') > 0,
  'aviso jogos_selados enfileirado pela F14.1'
);

-- 13) Vetor de ouro: bolão 00000000-0000-0000-0000-000000000001 selado às 20:04 BRT -> C028-3EBE
select pg_temp.lista_vetor() as lista_vetor \gset
set local cota.agora = '2026-12-30 20:04:00-03';
select is(
  interno.selar('00000000-0000-0000-0000-000000000001'::uuid, :'lista_vetor', 'manual') ->> 'codigo_publico',
  'C028-3EBE',
  'selo calculado no banco bate o vetor C028-3EBE (item 15)'
);

-- 14) Orçamento 500 -> sem_jogos_para_selar (D-13.3)
select pg_temp.bolao_fechavel(1, 1, 0, 500) as bolao_zero \gset
select organizador_id as org_zero from public.bolao where id = :'bolao_zero' \gset
set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao_zero');
set local cota.agora = '2026-12-30 20:00:00-03';
select interno.finalizar_conciliacao(:'bolao_zero');
select interno.montar_jogos(
  :'bolao_zero', 'final', (select base_final_hash from public.fechamento where bolao_id = :'bolao_zero'),
  '{"formato":"so6","custo_ct":0,"sobra_ct":500,"resumo":{"dezenas_sugeridas_usadas":0},"jogos":[]}'::jsonb
) as lista_zero \gset
select testes.entrar_como(:'org_zero');
select throws_ok(
  format($$ select public.selar_lista(%L, %L) $$, :'bolao_zero', :'lista_zero'),
  'P0001', 'sem_jogos_para_selar',
  'orçamento 500 não sela (D-13.3)'
);

-- 15) Config com passe_ligado = true -> passe_ligado_sem_suporte
select testes.sair();
select testes.inserir_config('teste_passe', 1, tstzrange('2026-12-01', null), '{}'::jsonb, 3000, 600, '{"passe_ligado": true}'::jsonb) as cfg_passe \gset
select pg_temp.bolao_fechavel(2, 2, 0, 600) as bolao_passe \gset
select organizador_id as org_passe from public.bolao where id = :'bolao_passe' \gset
update public.bolao set config_versao_id = :'cfg_passe' where id = :'bolao_passe';
set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao_passe');
set local cota.agora = '2026-12-30 20:00:00-03';
select interno.finalizar_conciliacao(:'bolao_passe');
select pg_temp.lista_json_so6(2, 1200, 600) as lista2 \gset
select interno.montar_jogos(
  :'bolao_passe', 'final', (select base_final_hash from public.fechamento where bolao_id = :'bolao_passe'), :'lista2'::jsonb
) as lista_passe \gset
select testes.entrar_como(:'org_passe');
select throws_ok(
  format($$ select public.selar_lista(%L, %L) $$, :'bolao_passe', :'lista_passe'),
  'P0001', 'passe_ligado_sem_suporte',
  'flags.passe_ligado = true bloqueia selo com passe_ligado_sem_suporte'
);

select * from finish();
rollback;
