-- F08.6: finalizar_conciliacao congela a base elegível, vence reservas sem pagamento confirmado,
-- abre verificacao_pendente (D-13.11) e devolucao_fora_do_jogo, e enfileira avisos pela F14.1.
begin;
\ir _apoio/F08_cenarios.psql
select plan(13);

-- 42 cotas de 2.500: 34 pagas antes do fechamento + 2 confirmadas durante as 2 h = 36 pagas;
-- 2 reservas de 1 cota com pagamento informado; 1 reserva de 1 cota sem pagamento;
-- 1 reserva de 2 cotas com Pix divergente de 5.100 para 5.000; 1 cota livre.
select pg_temp.bolao_fechavel(42, 34, 4, 2500) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset

create or replace function pg_temp.preparar_cenario_f08_6(p_bolao uuid, p_org uuid)
returns void
language plpgsql
as $$
declare
  v_chave_id uuid := (select id from public.chave_pix_historico where bolao_id = p_bolao and versao = 1);
  v_res_sem_pag uuid[];
  v_part_div uuid;
  v_res_div uuid;
  v_cota_extra uuid;
  v_r record;
begin
  select array_agg(r.id order by r.id) into v_res_sem_pag
    from public.reserva r
   where r.bolao_id = p_bolao
     and not exists (select 1 from public.pagamento p where p.reserva_id = r.id);

  v_res_div := v_res_sem_pag[2];
  select participante_id into v_part_div from public.reserva where id = v_res_div;

  select id into v_cota_extra from public.cota where reserva_id = v_res_sem_pag[3] limit 1;
  update public.cota set reserva_id = v_res_div, titular_id = v_part_div, estado = 'aguardando_pagamento'
   where id = v_cota_extra;
  update public.cota set estado = 'aguardando_pagamento' where reserva_id = v_res_div;
  update public.reserva set total_ct = 5000 where id = v_res_div;

  update public.cota set reserva_id = null, titular_id = null, estado = 'livre'
   where reserva_id = v_res_sem_pag[4];
  delete from public.reserva where id in (v_res_sem_pag[3], v_res_sem_pag[4]);

  insert into public.pagamento (
    bolao_id, reserva_id, recebedor_versao_id, meio, estado,
    valor_esperado_ct, valor_recebido_ct, informado_em
  )
  values (
    p_bolao, v_res_div, v_chave_id, 'pix_chave', 'divergente',
    5000, 5100, '2026-12-30 17:50:00-03'::timestamptz
  );

  perform set_config('cota.ambiente', 'teste', true);
  perform set_config('cota.agora', '2026-12-30 18:00:00-03', true);
  perform interno.fechar_bolao_servico(p_bolao);

  -- Durante as 2 h (18:30), confirma 2 das 4 reservas informadas (34 + 2 = 36 pagas)
  for v_r in
    select p.id as pag_id, p.reserva_id
      from public.pagamento p
     where p.bolao_id = p_bolao and p.estado = 'informado'
     order by p.id
     limit 2
  loop
    update public.pagamento
       set estado = 'confirmado', valor_recebido_ct = valor_esperado_ct,
           confirmado_por = p_org, confirmado_em = '2026-12-30 18:30:00-03'::timestamptz
     where id = v_r.pag_id;
    insert into public.pagamento_cota (pagamento_id, cota_id, valor_alocado_ct, ativo)
    select v_r.pag_id, c.id, c.valor_ct, true from public.cota c where c.reserva_id = v_r.reserva_id;
    update public.cota set estado = 'paga' where reserva_id = v_r.reserva_id;
  end loop;
end;
$$;

select pg_temp.preparar_cenario_f08_6(:'bolao', :'organizador');

set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 19:59:59-03';
select throws_ok(
  format($$ select interno.finalizar_conciliacao(%L) $$, :'bolao'),
  'P0001', 'prazo_nao_vencido',
  'antes do corte recusa'
);

set local cota.agora = '2026-12-30 20:00:00-03';
select isnt(
  (interno.finalizar_conciliacao(:'bolao')).finalizado_em,
  null,
  'finaliza no conciliacao_ate'
);

select is(
  (select count(*) from public.cota_elegivel ce join public.fechamento f on f.id = ce.fechamento_id where f.bolao_id = :'bolao'),
  36::bigint,
  '36 cotas elegíveis'
);

select is(
  (select orcamento_ct from public.fechamento where bolao_id = :'bolao'),
  90000::bigint,
  'orçamento congelado em 90.000 ct (§8.1)'
);

select is(
  (select count(*) from public.pagamento where bolao_id = :'bolao' and estado = 'verificacao_pendente'),
  2::bigint,
  '2 informados viram verificacao_pendente (D-13.11)'
);

select is(
  (select count(*) from public.reserva where bolao_id = :'bolao' and estado = 'expirada'),
  4::bigint,
  '4 reservas sem pagamento confirmado vencem (D-01)'
);

select is(
  (select sum(valor_ct)::bigint from public.ajuste_cota where bolao_id = :'bolao' and tipo = 'devolucao_fora_do_jogo' and estado = 'pendente'),
  5100::bigint,
  'Pix divergente vira devolução pendente de 5.100 ct'
);

select is(
  (select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'conciliacao_encerrada'),
  1::bigint,
  'evento conciliacao_encerrada gravado'
);

select lives_ok(
  format($$ select interno.finalizar_conciliacao(%L) $$, :'bolao'),
  'segunda chamada sem efeito'
);

select is(
  (select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'conciliacao_encerrada'),
  1::bigint,
  'uma finalização por bolão'
);

select is(
  (select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'cota_fora_do_jogo'),
  4::bigint,
  'um aviso cota_fora_do_jogo por reserva vencida (F14.1), sem repetir'
);

select ok(
  (select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'verificacao_pendente') = 1
  and (select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'jogos_prontos_selar') = 1,
  'organizador recebe verificacao_pendente e jogos_prontos_selar'
);

-- Job interno.finalizar_vencidas() finaliza outro bolão vencido
select pg_temp.bolao_fechavel(4, 4, 0, 2500) as bolao2 \gset
set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao2');
set local cota.agora = '2026-12-30 20:01:00-03';
select is(interno.finalizar_vencidas(), 1, 'finalizar_vencidas finaliza 1 bolão pendente');

select * from finish();
rollback;
