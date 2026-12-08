-- F14.1 (unitário): notificacao, modelo_aviso, formatar_centavos, renderizar_aviso,
-- enfileirar_aviso e enfileirar_aviso_membros. Review Focus 1 (deduplicação).
begin;
\ir _apoio/F14_cenarios.psql
select plan(66);

-- ===== estrutura =====
select has_table('public', 'notificacao', 'notificacao existe');
select has_table('public', 'modelo_aviso', 'modelo_aviso existe');
select col_is_pk('public', 'notificacao', 'id', 'notificacao.id é a chave');
select col_is_pk('public', 'modelo_aviso', 'tipo', 'modelo_aviso.tipo é a chave');
select col_default_is('public', 'notificacao', 'estado', 'pendente', 'estado nasce pendente');
select col_default_is('public', 'notificacao', 'tentativas', '0', 'tentativas nasce zero');
select col_not_null('public', 'notificacao', 'destinatario_id', 'destinatário obrigatório');
select col_is_null('public', 'notificacao', 'bolao_id', 'bolão opcional (aviso de conta)');
select ok((select indisunique from pg_index i join pg_class c on c.oid = i.indexrelid
            where i.indrelid = 'public.notificacao'::regclass
              and pg_get_indexdef(i.indexrelid) like '%(destinatario_id, tipo, referencia)%'), 'único (destinatario_id, tipo, referencia)');
select ok(exists (select 1 from pg_indexes where schemaname = 'public' and tablename = 'notificacao'
                   and indexdef like '%(destinatario_id, data_alvo DESC)%'), 'índice (destinatario_id, data_alvo desc)');
select ok(exists (select 1 from pg_indexes where schemaname = 'public' and tablename = 'notificacao'
                   and indexdef like '%(estado, proxima_tentativa_em)%'), 'índice (estado, proxima_tentativa_em)');
select ok((select relrowsecurity from pg_class where oid = 'public.notificacao'::regclass), 'notificacao com RLS');
select ok((select relrowsecurity from pg_class where oid = 'public.modelo_aviso'::regclass), 'modelo_aviso com RLS');
select throws_ok(format($$ insert into public.notificacao (destinatario_id, tipo, referencia, titulo, corpo, link, estado)
  values (%L, 'cota_confirmada', 'x', 't', 'c', '/l', 'lida') $$, :'perfil_a'), '23514', null, 'estado fora da lista');
select throws_ok(format($$ insert into public.notificacao (destinatario_id, tipo, referencia, titulo, corpo, link)
  values (%L, 'tipo_que_nao_existe', 'x', 't', 'c', '/l') $$, :'perfil_a'), '23503', null, 'tipo precisa existir em modelo_aviso');
select throws_ok($$ insert into public.notificacao (destinatario_id, tipo, referencia, titulo, corpo, link)
  values (gen_random_uuid(), 'cota_confirmada', 'x', 't', 'c', '/l') $$, '23503', null, 'destinatário precisa ser um perfil');

-- ===== seed de modelo_aviso =====
select is((select count(*) from public.modelo_aviso where tipo in ('repasse_contestado', 'chave_premio_pendente', 'rateio_pendente', 'prazo_resgate', 'bolao_encerrado'))::int, 5, 'catálogo inclui os modelos da F12');
select is((select titulo || ' | ' || corpo || ' | ' || link from public.modelo_aviso where tipo = 'pagamento_informado'),
  '{nome} avisou que pagou | Confira {valor_ct} ({txid}) no seu extrato. | /bolao/{bolao_id}/pessoas', 'modelo pagamento_informado');
select is(array(select tipo from public.modelo_aviso
  where (titulo || corpo || link) ~* '\{[a-z_]*(telefone|cpf|chave_pix|email|comprovante)[a-z_]*\}'), '{}'::text[],
  'nenhum modelo leva telefone, CPF, chave Pix, e-mail ou comprovante');
select is(array(select tipo from public.modelo_aviso where link !~ '^/'), '{}'::text[], 'todo link é caminho interno do app');
select is(array(select tipo from public.modelo_aviso where (titulo || corpo) ~ 'às \{[a-z_]*_em\}' order by tipo), '{}'::text[],
  'PGX-433: a data já sai como "dd/MM às HH:mm", então o modelo não põe outro "às" antes');

-- ===== formatar_centavos =====
select is(interno.formatar_centavos(123456), 'R$ 1.234,56', 'dinheiro');
select is(interno.formatar_centavos(0), 'R$ 0,00', 'zero');
select is(interno.formatar_centavos(5), 'R$ 0,05', 'centavos com zero à esquerda');
select is(interno.formatar_centavos(100000000), 'R$ 1.000.000,00', 'milhão');
select is(interno.formatar_centavos(-2550), '-R$ 25,50', 'negativo');

-- ===== renderizar_aviso =====
select is(interno.renderizar_aviso('Confira {valor_ct} ({txid})', '{"valor_ct":5000,"txid":"FIRMA26C07"}', 'America/Sao_Paulo'),
  'Confira R$ 50,00 (FIRMA26C07)', 'marcadores');
select is(interno.renderizar_aviso('antes de {fecha_em}', '{"fecha_em":"2026-12-30T21:00:00Z"}', 'America/Sao_Paulo'),
  'antes de 30/12 às 18:00', 'data no fuso do concurso');
select is(interno.renderizar_aviso('até {conciliacao_ate}', '{"conciliacao_ate":"2026-12-30T23:00:00Z"}', 'America/Sao_Paulo'),
  'até 30/12 às 20:00', 'chave _ate também é data');
select is(interno.renderizar_aviso('{a} e {a}', '{"a":"x"}', 'America/Sao_Paulo'), 'x e x', 'marcador repetido');
select is(interno.renderizar_aviso('sem marcador', '{}', 'America/Sao_Paulo'), 'sem marcador', 'texto sem marcador fica igual');
select is(interno.renderizar_aviso('{nome} pediu', '{"nome":"{txid}","txid":"NAO"}', 'America/Sao_Paulo'), '{txid} pediu',
  'valor com chaves não é substituído de novo');
select is(interno.renderizar_aviso('{jogos} jogos', '{"jogos":12}', 'America/Sao_Paulo'), '12 jogos', 'número sai como texto');
select throws_ok($$ select interno.renderizar_aviso('oi {nome}', '{}', 'America/Sao_Paulo') $$, 'P0001', 'parametro_aviso_ausente', 'marcador sem valor');
select throws_ok($$ select interno.renderizar_aviso('oi {nome}', '{"nome":null}', 'America/Sao_Paulo') $$, 'P0001', 'parametro_aviso_ausente', 'marcador com null');
select throws_ok($$ select interno.renderizar_aviso('{valor_ct}', '{"valor_ct":"abc"}', 'America/Sao_Paulo') $$, 'P0001', 'parametro_aviso_invalido', 'dinheiro não numérico');
select throws_ok($$ select interno.renderizar_aviso('{fecha_em}', '{"fecha_em":"ontem"}', 'America/Sao_Paulo') $$, 'P0001', 'parametro_aviso_invalido', 'data inválida');
select throws_ok($$ select interno.renderizar_aviso('{fecha_em}', '{"fecha_em":"2026-12-31"}', 'America/Sao_Paulo') $$, 'P0001', 'parametro_aviso_invalido',
  'revisão: data sem fuso explícito é recusada (não depende do fuso da sessão)');

-- ===== enfileirar_aviso =====
select isnt(interno.enfileirar_aviso(:'perfil_a', 'cota_confirmada', :'bolao', 'pagamento:p1:confirmado'), null, 'grava');
select is(interno.enfileirar_aviso(:'perfil_a', 'cota_confirmada', :'bolao', 'pagamento:p1:confirmado'), null,
  'Review Focus 1: mesma referência não duplica (retentativa devolve null)');
select is((select count(*) from public.notificacao where referencia = 'pagamento:p1:confirmado')::int, 1,
  'Review Focus 1: uma linha só depois da retentativa');
select is((select titulo from public.notificacao where referencia = 'pagamento:p1:confirmado'), 'Cota confirmada no Bolão da Firma',
  'título renderizado com o nome do bolão');
select is((select estado || '/' || tentativas from public.notificacao where referencia = 'pagamento:p1:confirmado'), 'pendente/0', 'nasce pendente');
select throws_ok(format('select interno.enfileirar_aviso(%L, %L, %L, %L)', :'perfil_a', 'pagamento_informado', :'bolao', 'x'),
  'P0001', 'parametro_aviso_ausente');
select throws_ok(format('select interno.enfileirar_aviso(%L, %L, %L, %L)', :'perfil_a', 'nao_existe', :'bolao', 'x'),
  'P0001', 'tipo_aviso_inexistente');
select throws_ok(format('select interno.enfileirar_aviso(%L, %L, gen_random_uuid(), %L)', :'perfil_a', 'cota_confirmada', 'x'),
  'P0001', 'bolao_inexistente');
select throws_ok(format('select interno.enfileirar_aviso(%L, %L, %L, %L)', :'perfil_a', 'cota_confirmada', :'bolao', ''),
  'P0001', 'referencia_aviso_ausente');
select is(interno.enfileirar_aviso(null, 'cota_confirmada', :'bolao', 'pagamento:p9:confirmado'), null, 'sem destinatário (cadastro manual) não grava');
select is((select count(*) from public.notificacao where referencia = 'pagamento:p9:confirmado')::int, 0, 'nada gravado sem destinatário');
-- mesma referência para outra pessoa ou outro tipo é outro aviso
select isnt(interno.enfileirar_aviso(:'perfil_b', 'cota_confirmada', :'bolao', 'pagamento:p1:confirmado'), null, 'outra pessoa, mesma referência: grava');
select isnt(interno.enfileirar_aviso(:'perfil_a', 'reserva_expirada', :'bolao', 'pagamento:p1:confirmado', '{"codigo":"FIRMA2345"}'), null, 'outro tipo, mesma referência: grava');
-- marcadores automáticos e link
select interno.enfileirar_aviso(:'perfil_a', 'pagamento_informado', :'bolao', 'pagamento:p2:informado',
  '{"nome":"Beto T.","valor_ct":5000,"txid":"FIRMA26C07"}') as n_pi \gset
select is((select titulo || ' | ' || corpo || ' | ' || link from public.notificacao where id = :'n_pi'),
  'Beto T. avisou que pagou | Confira R$ 50,00 (FIRMA26C07) no seu extrato. | /bolao/' || :'bolao' || '/pessoas',
  'título, corpo e link renderizados');
select interno.enfileirar_aviso(:'perfil_a', 'devolucao_registrada', :'bolao', 'ajuste:a1:devolucao:1', '{"valor_ct":2500}') as n_dev \gset
select is((select corpo from public.notificacao where id = :'n_dev'), 'Carlos registrou a devolução de R$ 25,00.', '{organizador} = nome curto do organizador');
select interno.enfileirar_aviso(:'perfil_a', 'sugerir_dezenas', :'bolao', 'bolao:x:sugerir', '{"fecha_em":"2026-12-30T21:00:00Z"}',
  '2026-12-29 12:00-03') as n_ag \gset
select is((select data_alvo from public.notificacao where id = :'n_ag'), '2026-12-29 12:00-03'::timestamptz, 'data_alvo agendada gravada');
select is((select corpo from public.notificacao where id = :'n_ag'), 'Sugira até 6 números no Bolão da Firma antes de 30/12 às 18:00.', 'data no fuso do concurso do bolão');
-- {codigo}: lido do convite ativo quando a tabela existir (F04). Sem convite ativo (antes da F04, link
-- revogado ou vencido) o aviso não pode derrubar a transação do fato: o link cai para a página do bolão.
select interno.enfileirar_aviso(:'perfil_a', 'reserva_expirada', :'bolao', 'reserva:r0:expirada') as n_sem_convite \gset
select is((select link from public.notificacao where id = :'n_sem_convite'), '/bolao/' || :'bolao',
  'revisão: sem convite, link cai para /bolao/<id>');
-- a tabela convite existe desde a F04.1 (antes, este teste a criava aqui)
insert into public.convite (bolao_id, codigo, revogado_em) values (:'bolao', 'FIRMAVELHO', now());
insert into public.convite (bolao_id, codigo, finalidade) values (:'bolao', 'FIRMACOORG', 'coorganizacao');
insert into public.convite (bolao_id, codigo, expira_em) values (:'bolao', 'FIRMAVENC', now() - interval '1 minute');
select interno.enfileirar_aviso(:'perfil_a', 'vaga_lista_espera', :'bolao', 'fila:f0:oferta:1') as n_revogado \gset
select is((select link from public.notificacao where id = :'n_revogado'), '/bolao/' || :'bolao',
  'revisão: só convite revogado, vencido ou de co-organização → link cai para /bolao/<id>');
insert into public.convite (bolao_id, codigo) values (:'bolao', 'FIRMA2345');
-- valores que entram no link: só [A-Za-z0-9_-] (nada de / ? # ..)
select throws_ok(format($$ select interno.enfileirar_aviso(%L, 'reserva_vencendo', %L, 'reserva:r7:vencendo', '{"reserva_id":"../../conta"}') $$,
  :'perfil_a', :'bolao'), 'P0001', 'parametro_aviso_invalido', 'revisão: valor com / no link é recusado');
select interno.enfileirar_aviso(:'perfil_a', 'reserva_expirada', :'bolao', 'reserva:r1:expirada') as n_cod \gset
select is((select link from public.notificacao where id = :'n_cod'), '/b/FIRMA2345', '{codigo} = convite de participação ativo');
-- dado pessoal nos parâmetros é recusado
select throws_ok(format($$ select interno.enfileirar_aviso(%L, 'pagamento_informado', %L, 'pg:3', '{"nome":"B","valor_ct":1,"txid":"T","telefone":"+5569999991402"}') $$,
  :'perfil_a', :'bolao'), 'P0001', 'dados_pessoais_no_aviso', 'telefone nos parâmetros é recusado');
select throws_ok(format($$ select interno.enfileirar_aviso(%L, 'pagamento_informado', %L, 'pg:4', '{"nome":"B","valor_ct":1,"txid":"T","chave_pix":"x@y"}') $$,
  :'perfil_a', :'bolao'), 'P0001', 'dados_pessoais_no_aviso', 'chave Pix nos parâmetros é recusada');
-- aviso de conta (sem bolão)
select throws_ok(format($$ select interno.enfileirar_aviso(%L, 'cota_confirmada', null, 'conta:1') $$, :'perfil_c'),
  'P0001', 'parametro_aviso_ausente', 'sem bolão, {bolao} não é preenchido sozinho');

-- ===== enfileirar_aviso_membros =====
select testes.dar_papel(:'bolao', :'perfil_a', 'participante');
select testes.dar_papel(:'bolao', :'perfil_b', 'participante');
select testes.dar_papel(:'bolao', :'perfil_c', 'participante', false);
select is(interno.enfileirar_aviso_membros(:'bolao', 'chave_pix_alterada', 'chave:v2'), 2, 'participantes ativos (inativo fica de fora)');
select is(interno.enfileirar_aviso_membros(:'bolao', 'chave_pix_alterada', 'chave:v2'), 0, 'Review Focus 1: repetir não gera avisos novos');
select is(interno.enfileirar_aviso_membros(:'bolao', 'bolao_cancelado', 'bolao:c', '{"motivo":"teste"}',
  array['participante', 'organizador'], array[:'perfil_a']::uuid[]), 2, 'participantes e organizador, menos o excluído');
select throws_ok(format($$ select interno.enfileirar_aviso_membros(%L, 'chave_pix_alterada', 'x', '{}', array['equipe']) $$, :'bolao'),
  'P0001', 'papel_invalido');
select * from finish();
rollback;
