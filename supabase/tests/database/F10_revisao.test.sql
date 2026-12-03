-- F10 (revisão): casos das Global Constraints e do Review Focus que faltavam.
-- D-15: apos_sorteio é testado primeiro e vale o sorteio real quando existe; grants das funções
-- internas; cobrança e aviso automático na mesma hora não duplicam o aviso; quem não tem cota
-- elegível não vê o botão de cobrar; participante não vê o caminho do original nem o arquivo.
begin;
set local cota.ambiente = 'teste';
\ir _apoio/F10_cenarios.psql
select plan(11);

-- D-15: sorteio real antes do limite_registro (17:00): às 16:30 já é apos_sorteio.
select concurso_id as concurso from public.bolao where id = :'bolao' \gset
update public.concurso set sorteio_real_em = '2026-12-31 16:00:00-03' where id = :'concurso';
select is(interno.classificar_recebimento(:'bolao', '2026-12-31 15:59:59-03'), 'no_prazo', 'antes do sorteio real e do limite: no prazo');
select is(interno.classificar_recebimento(:'bolao', '2026-12-31 16:30:00-03'), 'apos_sorteio',
  'D-15: apos_sorteio testado primeiro, mesmo antes do limite_registro');
update public.concurso set sorteio_real_em = null where id = :'concurso';
select is(interno.classificar_recebimento(:'bolao', '2026-12-31 17:00:00-03'), 'no_prazo', 'exatamente no limite ainda é no prazo');

-- Grants: interno.* só service_role; RPCs públicas só authenticated.
select ok(not has_function_privilege('authenticated', 'interno.registrar_bilhete(uuid, uuid, jsonb, jsonb, bytea, uuid[], text, uuid)', 'execute')
  and not has_function_privilege('authenticated', 'interno.autorizar_evidencia(uuid, uuid)', 'execute')
  and not has_function_privilege('authenticated', 'interno.gravar_carimbo(uuid, text, bytea, timestamptz)', 'execute')
  and not has_function_privilege('authenticated', 'interno.avisar_fotos_faltantes()', 'execute'),
  'funções internas da F10 fora do alcance de authenticated');
select ok(not has_function_privilege('anon', 'public.ler_cobertura_fotos(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.cobrar_fotos_organizador(uuid)', 'execute'),
  'anon não chama as RPCs de fotos');
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname in ('public', 'interno')
              and p.proname in ('autorizar_evidencia', 'classificar_recebimento', 'registrar_bilhete', 'enfileirar_carimbo_trg',
                                'carimbos_pendentes', 'gravar_carimbo', 'falhar_carimbo', 'disparar_carimbo', 'jogos_sem_foto',
                                'ler_cobertura_fotos', 'cobrar_fotos_organizador', 'avisar_fotos_faltantes', 'conferir_prova_registro')
              and not (p.proconfig @> array['search_path=""'])),
  0::bigint, 'todas as funções da F10 com search_path vazio');

-- Cobrança e aviso automático na mesma hora: o organizador recebe um aviso só (referência por janela).
set local cota.agora = '2026-12-31 12:10:00-03';
select testes.entrar_como(:'participante_pago');
select is(public.cobrar_fotos_organizador(:'bolao')->>'cobrado', 'true', 'participante cobra às 12:10');
select testes.sair();
select is(interno.avisar_fotos_faltantes(), 1, 'aviso automático na mesma hora');
select is((select count(*) from public.notificacao where bolao_id = :'bolao' and tipo = 'fotos_cobradas'
             and destinatario_id = :'organizador'), 1::bigint, 'cobrança e aviso automático na mesma hora não duplicam');

-- Quem não tem cota elegível não vê o botão de cobrar; participante não recebe o caminho do original.
select testes.entrar_como(:'participante_fora_do_jogo');
select is((public.ler_cobertura_fotos(:'bolao')->>'pode_cobrar')::boolean, false, 'sem cota elegível: pode_cobrar falso');
select testes.sair();
select interno.registrar_bilhete(:'bolao', :'organizador', :'orig', :'red', :'h1', array[:'jogo1']::uuid[], null, null) as _foto \gset
select testes.entrar_como(:'participante_pago');
select is((select (count(*), count(*) filter (where f ? 'caminho_original'))::text
             from jsonb_array_elements(public.ler_cobertura_fotos(:'bolao')->'fotos') f),
  '(1,0)', 'participante vê a foto sem caminho_original');

select * from finish();
rollback;
