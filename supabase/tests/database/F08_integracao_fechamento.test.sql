-- F08 integração: ciclo completo com papéis reais (fechar_bolao -> candidata provisória ->
-- confirmação nas 2 h via conciliar_pagamentos_manuais -> finalizar_conciliacao -> candidata final ->
-- selar_lista -> ler_lista_selada -> verificar cadeia de auditoria e avisos F14.1).
begin;
\ir _apoio/F08_cenarios.psql
select plan(12);

-- 38 cotas de 2.500: 36 pagas, 2 informadas
select pg_temp.bolao_fechavel(38, 36, 2, 2500) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select perfil_id as participante from public.bolao_papel where bolao_id = :'bolao' and papel = 'participante' and ativo limit 1 \gset
select reserva_id as res_inf_1 from public.pagamento where bolao_id = :'bolao' and estado = 'informado' order by id limit 1 \gset

set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 18:00:00-03';

-- 1) Organizador fecha o bolão às 18:00
select testes.entrar_como(:'organizador');
select is((public.fechar_bolao(:'bolao')).estado, 'fechado', '1. fechar_bolao aberto -> fechado');

-- 2) Serviço grava candidata provisória v1 (36 cotas = 90.000 -> 150 jogos)
select testes.sair();
select pg_temp.lista_json_so6(150, 90000, 600) as lista150 \gset
select pg_temp.lista_json_so6(154, 92500, 600) as lista154 \gset
select testes.entrar_servico();
select interno.montar_jogos(:'bolao', 'provisoria', interno.hash_base(:'bolao'), :'lista150'::jsonb) as lista_v1 \gset
select isnt(:'lista_v1'::uuid, null, '2. serviço grava candidata provisória v1 (150 jogos)');

-- 3) Durante as 2 h (18:30), organizador confirma 1 pagamento informado via F06 (37 cotas = 92.500)
set local cota.agora = '2026-12-30 18:30:00-03';
select testes.entrar_como(:'organizador');
select is(
  public.conciliar_pagamentos_manuais(
    :'bolao',
    jsonb_build_array(jsonb_build_object('reserva_id', :'res_inf_1', 'decisao', 'confirmar')),
    'int-f08-conf-001'
  ) #>> '{itens,0,estado}',
  'confirmado',
  '3. confirmação durante as 2 h entra na base'
);

-- 4) Serviço grava nova candidata provisória v2 (92.500 -> 154 jogos, sobra 100)
select testes.entrar_servico();
select interno.montar_jogos(:'bolao', 'provisoria', interno.hash_base(:'bolao'), :'lista154'::jsonb) as lista_v2 \gset
select isnt(:'lista_v2'::uuid, :'lista_v1'::uuid, '4. candidata muda de versão após confirmação nas 2 h');

-- 5) No corte (20:00), serviço finaliza conciliação com 37 elegíveis e 1 verificacao_pendente
set local cota.agora = '2026-12-30 20:00:00-03';
select is((interno.finalizar_conciliacao(:'bolao')).orcamento_ct, 92500::bigint, '5. finaliza com 37 cotas = 92.500 ct');

-- 6) Serviço grava candidata final v3 (154 jogos, sobra 100)
select testes.sair();
select base_final_hash as bfh from public.fechamento where bolao_id = :'bolao' \gset
select testes.entrar_servico();
select interno.montar_jogos(:'bolao', 'final', :'bfh'::bytea, :'lista154'::jsonb) as lista_v3 \gset
select isnt(:'lista_v3'::uuid, null, '6. serviço grava candidata final v3');

-- 7) Organizador tenta selar v2 antiga -> candidata_desatualizada (Review Focus 4)
set local cota.agora = '2026-12-30 20:04:00-03';
select testes.entrar_como(:'organizador');
select throws_ok(
  format($$ select public.selar_lista(%L, %L) $$, :'bolao', :'lista_v2'),
  'P0001', 'candidata_desatualizada',
  '7. v2 antiga recusa com candidata_desatualizada'
);

-- 8) Organizador sela v3 final -> montado
select is(public.selar_lista(:'bolao', :'lista_v3') ->> 'origem', 'manual', '8. selar_lista v3 com sucesso');

-- 9) Participante lê a lista selada com 154 jogos e semente revelada
select testes.entrar_como(:'participante');
select is(
  jsonb_array_length(public.ler_lista_selada(:'bolao') -> 'jogos'),
  154,
  '9. participante lê lista selada com 154 jogos'
);
select matches(
  public.ler_lista_selada(:'bolao') ->> 'semente_hex',
  '^[0-9a-f]{64}$',
  '10. semente revelada presente em ler_lista_selada'
);

-- 11) Avisos F14.1 completos no ciclo
select testes.sair();
select ok(
  exists (select 1 from public.notificacao where bolao_id = :'bolao' and tipo = 'bolao_fechado')
  and exists (select 1 from public.notificacao where bolao_id = :'bolao' and tipo = 'conciliacao_aberta')
  and exists (select 1 from public.notificacao where bolao_id = :'bolao' and tipo = 'cota_fora_do_jogo')
  and exists (select 1 from public.notificacao where bolao_id = :'bolao' and tipo = 'verificacao_pendente')
  and exists (select 1 from public.notificacao where bolao_id = :'bolao' and tipo = 'jogos_prontos_selar')
  and exists (select 1 from public.notificacao where bolao_id = :'bolao' and tipo = 'jogos_selados'),
  '11. todos os avisos do ciclo enfileirados pela F14.1'
);

-- 12) Cadeia de auditoria 100% íntegra
select is(interno.primeira_quebra_cadeia(:'bolao'), null, '12. cadeia de auditoria íntegra após ciclo completo F08');

select * from finish();
rollback;
