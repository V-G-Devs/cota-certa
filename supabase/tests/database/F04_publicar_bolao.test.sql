-- F04.5: publicar_bolao — configuração congelada, compromisso da semente, combinados e chave vigentes
-- (Review Focus 2 e 4).
begin;
\ir _apoio/F04_cenarios.psql
select plan(33);
select pg_temp.usuario('org') as org \gset
select pg_temp.usuario('outro') as outro \gset
select testes.aceitar_documentos(:'org');
select testes.aceitar_documentos(:'outro');
select testes.entrar_como(:'org');
select pg_temp.rascunho_valido(:'org') as b \gset
select pg_temp.rascunho_valido(:'org') as b3 \gset
select pg_temp.rascunho_valido(:'org') as b4 \gset
select public.publicar_bolao(:'b', 'publicar-1') as r \gset
select is(:'r'::jsonb->>'estado', 'aberto', 'resposta: aberto');
select is((select estado from bolao where id = :'b'), 'aberto', 'aberto');
select is((select config_versao_id from bolao where id = :'b'), :'config_teste'::uuid, 'config congelada');
select is((:'r'::jsonb->>'config_versao')::int, 1, 'resposta com a versão da configuração');
select is(length((select compromisso_semente from bolao where id = :'b')), 32, 'compromisso 32 bytes');
select is(:'r'::jsonb->>'compromisso_hex', encode((select compromisso_semente from bolao where id = :'b'), 'hex'), 'resposta com o compromisso em hex');
select is(:'r'::jsonb->>'codigo', (public.ler_rascunho(:'b'))->>'codigo', 'resposta com o código do convite');
select throws_ok(format('select semente_cifrada from public.bolao where id = %L', :'b'), '42501', null, 'cliente não lê a semente');
select testes.entrar_servico();
select is((select compromisso_semente from bolao where id = :'b'),
          interno.compromisso_semente(:'b', decode(interno.decifrar((select semente_cifrada from bolao where id = :'b')), 'hex')),
          'compromisso confere com a semente guardada');
select is(encode(interno.compromisso_semente(:'vetor_bolao_id', decode(:'vetor_semente_hex', 'hex')), 'hex'),
          :'vetor_compromisso_hex', 'mesmo resultado do vetor da F01 (obrigatório)');
select is((select hash from combinado_versao where bolao_id = :'b' and versao = 1),
          interno.hash_combinados((select conteudo from combinado_versao where bolao_id = :'b' and versao = 1)), 'hash dos combinados');
select is((select hash from combinado_versao where bolao_id = :'b' and versao = 1),
          extensions.digest(convert_to(interno.jcs((select conteudo from combinado_versao where bolao_id = :'b' and versao = 1)), 'UTF8'), 'sha256'),
          'hash = SHA-256 do JCS, não do texto do jsonb');
select is(:'r'::jsonb->>'combinados_hash_hex', encode((select hash from combinado_versao where bolao_id = :'b' and versao = 1), 'hex'), 'resposta com o hash');
select ok((select conteudo->'itens'->>2 from combinado_versao where bolao_id = :'b') = 'Centavos pelo maior resto, desempate pelo número da cota.', 'texto D-13.26');
select is((select jsonb_array_length(conteudo->'itens') from combinado_versao where bolao_id = :'b'), 10, 'dez itens fixos');
select is((select conteudo->'itens'->>4 from combinado_versao where bolao_id = :'b'),
  'Só entra no jogo a cota com pagamento confirmado até 2 h depois do fechamento.', 'item 5 com as horas da conciliação');
select is((select conteudo->'itens'->>5 from combinado_versao where bolao_id = :'b'),
  'O app monta os jogos no fechamento. Se o organizador não selar até 30/12 22:00, o app sela sozinho.', 'item 6 com o horário do selo (Brasília)');
select is((select conteudo->'parametros'->>'fecha_em' from combinado_versao where bolao_id = :'b'), '2099-12-30T21:00:00Z', 'instantes em texto UTC');
select isnt((select vigente_desde from chave_pix_historico where bolao_id = :'b' and versao = 1), null, 'chave vigente');
select is((select motivo from chave_pix_historico where bolao_id = :'b' and versao = 1), 'publicacao', 'motivo publicação');
select results_eq(format('select tipo from evento_auditoria where bolao_id = %L and tipo in (%L,%L) order by seq', :'b', 'bolao_publicado', 'semente_comprometida'),
  $$values ('bolao_publicado'::text), ('semente_comprometida')$$, 'eventos na ordem');
select is((select dados_publicaveis->>'compromisso' from evento_auditoria where bolao_id = :'b' and tipo = 'semente_comprometida'),
  :'r'::jsonb->>'compromisso_hex', 'evento publica o compromisso');
select testes.sair();
select is(interno.primeira_quebra_cadeia(:'b'), null, 'cadeia de auditoria íntegra');
-- Review Focus 4: duplo toque / rede que cai → mesma chave devolve a mesma resposta, sem nova semente
select testes.entrar_como(:'org');
select is(public.publicar_bolao(:'b', 'publicar-1')->>'compromisso_hex', :'r'::jsonb->>'compromisso_hex', 'RF4: idempotente');
select is((select count(*)::int from evento_auditoria where bolao_id = :'b' and tipo = 'semente_comprometida'), 1, 'RF4: um só compromisso');
select throws_ok(format('select public.publicar_bolao(%L, %L)', :'b', 'publicar-2'), 'P0001', 'estado_invalido', 'RF4: outra chave depois de publicado');
select is((select count(*)::int from evento_auditoria where bolao_id = :'b' and tipo = 'bolao_publicado'), 1, 'RF4: um só evento de publicação');
-- Review Focus 2: configuração nova depois da publicação não afeta o publicado, mas muda o rascunho
select pg_temp.publicar_config_teste('{"preco_base_ct": 700}');
select is((public.config_vigente(:'b')).id, :'config_teste'::uuid, 'RF2: publicado mantém versão');
select is((public.ler_rascunho(:'b3')->'regras'->>'preco_base_ct')::int, 700, 'RF2: rascunho vê a configuração nova');
select (public.criar_bolao('Outro bolão', :'concurso_teste', 'ouro', 'chave-k9-publicar')->>'bolao_id') as b2 \gset
select throws_ok(format('select public.publicar_bolao(%L, %L)', :'b2', 'publicar-3'), 'P0001', 'chave_pix_ausente');
select testes.entrar_como(:'outro');
select throws_ok(format('select public.publicar_bolao(%L, %L)', :'b4', 'publicar-5'), 'P0001', 'sem_permissao', 'só o organizador publica');
-- prazo vencido no rascunho: revalidado na publicação
select testes.sair();
update public.bolao set fecha_em = now() - interval '1 hour' where id = :'b4';
select testes.entrar_como(:'org');
select throws_ok(format('select public.publicar_bolao(%L, %L)', :'b4', 'publicar-6'), 'P0001', 'fechamento_no_passado', 'revalida o prazo');
-- o gancho de suspensão da F02 é chamado na publicação (corpo trocado só nesta transação)
select testes.sair();
create or replace function interno.exigir_sem_suspensao(p_perfil_id uuid, p_bolao_id uuid) returns void
  language plpgsql set search_path = '' as $$ begin perform interno.falhar('bolao_suspenso'); end $$;
select testes.entrar_como(:'org');
select throws_ok(format('select public.publicar_bolao(%L, %L)', :'b3', 'publicar-4'), 'P0001', 'bolao_suspenso', 'gancho de suspensão');
select * from finish();
rollback;
