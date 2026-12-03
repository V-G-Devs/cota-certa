-- F08.9: cancelar_bolao até o selo (e após o selo só sem aposta registrada), motivo obrigatório,
-- devoluções pendentes por cota paga (Review Focus 5), idempotência e avisos F14.1.
begin;
\ir _apoio/F08_cenarios.psql
select plan(10);

-- Bolão 1: fechado durante as 2 h, com 3 cotas pagas e 1 informada
select pg_temp.bolao_fechavel(4, 3, 1, 2500) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select perfil_id as coorganizador from public.bolao_papel where bolao_id = :'bolao' and papel = 'coorganizador' and ativo limit 1 \gset

set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao');

-- 1) Motivo vazio -> motivo_obrigatorio (D-13.3)
select testes.entrar_como(:'organizador');
select throws_ok(
  format($$ select public.cancelar_bolao(%L, '', 'cancel-key-01') $$, :'bolao'),
  'P0001', 'motivo_obrigatorio',
  'motivo obrigatório (D-13.3)'
);

-- 2) Motivo curto (< 5 chars) -> motivo_obrigatorio
select throws_ok(
  format($$ select public.cancelar_bolao(%L, 'oi', 'cancel-key-01') $$, :'bolao'),
  'P0001', 'motivo_obrigatorio',
  'motivo com menos de 5 caracteres é recusado'
);

-- 3) Co-organizador não cancela
select testes.entrar_como(:'coorganizador');
select throws_ok(
  format($$ select public.cancelar_bolao(%L, 'Grupo desistiu', 'cancel-key-01') $$, :'bolao'),
  'P0001', 'sem_permissao',
  'co-organizador não cancela'
);

-- 4..9) Organizador cancela durante as 2 h (Review Focus 5)
select testes.entrar_como(:'organizador');
set local cota.agora = '2026-12-30 19:00:00-03';
select is(
  (public.cancelar_bolao(:'bolao', 'Grupo desistiu', 'cancel-key-01')).estado,
  'cancelado',
  'cancela durante as 2 h'
);

select testes.sair();
select is(
  (select count(*) from public.ajuste_cota where bolao_id = :'bolao' and tipo = 'devolucao_cancelamento' and estado = 'pendente'),
  3::bigint,
  'Review Focus 5: uma devolução pendente por cota paga'
);
select is(
  (select count(*) from public.evento_auditoria where bolao_id = :'bolao' and tipo = 'bolao_cancelado'),
  1::bigint,
  'um evento bolao_cancelado'
);

-- Repetição com mesma chave não duplica devoluções
select testes.entrar_como(:'organizador');
select lives_ok(
  format($$ select public.cancelar_bolao(%L, 'Grupo desistiu', 'cancel-key-01') $$, :'bolao'),
  'mesma chave devolve a linha sem repetir'
);

select testes.sair();
select is(
  (select count(*) from public.ajuste_cota where bolao_id = :'bolao' and tipo = 'devolucao_cancelamento'),
  3::bigint,
  'sem duplicar devoluções na retentativa'
);
select ok(
  (select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'bolao_cancelado') > 0,
  'membros avisados pela F14.1'
);

-- 10) Bolão 2 montado, com interno.tem_aposta_registrada redefinida no teste para true -> recusa
select pg_temp.bolao_fechavel(2, 2, 0, 600) as bolao2 \gset
select organizador_id as org2 from public.bolao where id = :'bolao2' \gset
set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao2');
set local cota.agora = '2026-12-30 20:00:00-03';
select interno.finalizar_conciliacao(:'bolao2');
select pg_temp.lista_json_so6(2, 1200, 600) as lista2 \gset
select interno.montar_jogos(
  :'bolao2', 'final', (select base_final_hash from public.fechamento where bolao_id = :'bolao2'), :'lista2'::jsonb
) as lista2_id \gset
select interno.selar(:'bolao2', :'lista2_id', 'manual');

create or replace function interno.tem_aposta_registrada(p_bolao_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$ select true; $$;

select testes.entrar_como(:'org2');
select throws_ok(
  format($$ select public.cancelar_bolao(%L, 'Mudou de ideia', 'cancel-key-02') $$, :'bolao2'),
  'P0001', 'cancelamento_com_aposta_registrada',
  'depois do selo só cancela sem aposta registrada'
);

select * from finish();
rollback;
