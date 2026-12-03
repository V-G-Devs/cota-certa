-- F08 (revisão): as tarefas agendadas de fechar e de finalizar não podem falhar em silêncio.
-- Um bolão com erro não derruba os demais, mas a equipe recebe o alerta_montado (F15.2) com o código
-- do erro; senão o bolão fica parado em `aberto`/`fechado` sem ninguém saber.
begin;
\ir _apoio/F08_cenarios.psql
select plan(8);

set local cota.ambiente = 'teste';

-- Bolão A: fecha_em 31/12 05:00 faz o selo limite (09:00) passar da abertura das lotéricas (08:00).
select pg_temp.bolao_fechavel(2, 2, 0, 2500) as bolao_ruim \gset
update public.bolao set fecha_em = '2026-12-31 05:00:00-03' where id = :'bolao_ruim';
-- Bolão B: normal, fecha 30/12 18:00.
select pg_temp.bolao_fechavel(2, 2, 0, 2500) as bolao_bom \gset

set local cota.agora = '2026-12-31 05:01:00-03';
select is(interno.fechar_vencidos(), 1, 'fecha o bolão bom mesmo com o outro falhando');
select is((select estado from public.bolao where id = :'bolao_ruim'), 'aberto', 'bolão com erro continua aberto');
select is(
  (select count(*) from public.ocorrencia
    where bolao_id = :'bolao_ruim' and tipo = 'alerta_montado' and origem = 'sistema'),
  1::bigint,
  'falha do fechamento automático abre alerta_montado para a equipe'
);
select is(
  (select op.dados ->> 'motivo' from public.ocorrencia o
     join public.ocorrencia_privado op on op.ocorrencia_id = o.id
    where o.bolao_id = :'bolao_ruim' and o.tipo = 'alerta_montado'),
  'erro_fechamento',
  'alerta diz que foi o fechamento'
);
select is(
  (select op.dados ->> 'erro' from public.ocorrencia o
     join public.ocorrencia_privado op on op.ocorrencia_id = o.id
    where o.bolao_id = :'bolao_ruim' and o.tipo = 'alerta_montado'),
  'configuracao_invalida',
  'alerta traz o código do erro'
);
select interno.fechar_vencidos();
select is(
  (select count(*) from public.ocorrencia where bolao_id = :'bolao_ruim' and tipo = 'alerta_montado'),
  1::bigint,
  'job repetido não duplica o alerta'
);

-- Finalização: simula uma falha no pedido de montagem final só neste teste (rollback no fim).
create or replace function interno.solicitar_montagem(p_bolao_id uuid, p_base text)
returns bigint language plpgsql security definer set search_path = '' as $$
begin
  if p_base = 'final' then
    perform interno.falhar('falha_simulada');
  end if;
  return null;
end;
$$;

set local cota.agora = '2026-12-30 20:00:00-03';
select is(interno.finalizar_vencidas(), 0, 'finalização que falha não conta');
select is(
  (select op.dados ->> 'motivo' from public.ocorrencia o
     join public.ocorrencia_privado op on op.ocorrencia_id = o.id
    where o.bolao_id = :'bolao_bom' and o.tipo = 'alerta_montado'),
  'erro_finalizacao',
  'falha da finalização automática abre alerta_montado'
);

select * from finish();
rollback;
