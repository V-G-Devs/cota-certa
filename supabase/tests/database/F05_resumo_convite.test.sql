-- F05.2: resumo público do convite (interno.resumo_convite) e o serviço chamado pela Edge obter_convite
-- (public.servico_obter_convite), com o limite por IP (Review Focus 5) e sem dado pessoal (D-14.7).
begin;
\ir _apoio/F05_cenarios.psql
select plan(32);
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org') as b \gset
select testes.sair();
select codigo as cod from convite where bolao_id = :'b' and finalidade = 'participacao' \gset
select testes.entrar_servico();
select is(interno.resumo_convite(lower(:'cod') || ' ')->>'situacao', 'ok', 'RF5: minúsculas e espaço abrem o mesmo convite');
select is(interno.resumo_convite(' ' || substr(:'cod', 1, 3) || '-' || substr(:'cod', 4))->>'situacao', 'ok', 'hífen e espaço ignorados');
select is(interno.resumo_convite(:'cod')->'combinados'->>'hash_hex',
  encode(extensions.digest(convert_to(interno.jcs((select conteudo from public.combinado_versao where bolao_id = :'b' and versao = 1)), 'UTF8'), 'sha256'), 'hex'),
  'hash dos combinados por JCS');
select is(jsonb_array_length(interno.resumo_convite(:'cod')->'combinados'->'itens'), 10, 'itens dos combinados');
select is(interno.resumo_convite(:'cod')->'contagens'->>'disponiveis', '40', 'contagem');
select is(interno.resumo_convite(:'cod')->'contagens'->>'participantes', '0', 'ninguém dentro ainda');
select is((interno.resumo_convite(:'cod')->>'lotado')::boolean, false, 'não lotado');
select is(interno.resumo_convite(:'cod')->'bolao'->'organizador'->>'iniciais', 'OR', 'iniciais do organizador');
select is((interno.resumo_convite(:'cod')->'bolao'->'organizador'->>'verificado')::boolean, true, 'organizador verificado');
select is(interno.resumo_convite(:'cod')->'bolao'->>'cota_ct', '2500', 'valor da cota');
select is(interno.resumo_convite(:'cod')->'minha_situacao', 'null'::jsonb, 'visitante sem situação');
select is(interno.resumo_convite('NAOEXISTE')->>'situacao', 'inexistente', 'inexistente');
select is(interno.resumo_convite(:'cod', :'org')->'minha_situacao'->>'papel', 'organizador', 'situação do logado');
-- participante com cotas e outro na fila: o visitante vê só números (D-14.7, L-52)
select testes.sair();
select pg_temp.participante_apto('bruno') as bruno \gset
insert into participante (bolao_id, perfil_id, nome_curto, status, origem) values (:'b', :'bruno', 'Bruno L.', 'ativo', 'app') returning id as pb \gset
insert into participante_privado (participante_id, nome_completo) values (:'pb', 'Bruno Lima Secreto');
insert into reserva (bolao_id, participante_id, expira_em, total_ct) values (:'b', :'pb', now() + interval '48 hours', 5000) returning id as rb \gset
update cota set estado = 'reservada', reserva_id = :'rb', titular_id = :'pb' where bolao_id = :'b' and numero in (1, 2);
insert into aceite_combinado (participante_id, versao_id, hash, declarou_18, origem)
select :'pb', id, hash, true, 'app' from combinado_versao where bolao_id = :'b' and versao = 1;
select pg_temp.participante_apto('ana') as ana \gset
insert into participante (bolao_id, perfil_id, nome_curto, status, origem) values (:'b', :'ana', 'Ana P.', 'na_fila', 'app') returning id as pa \gset
insert into fila_entrada (bolao_id, participante_id, motivo, quantidade, entrou_em) values (:'b', :'pa', 'lotacao', 2, now() - interval '1 minute');
select pg_temp.participante_apto('caio') as caio \gset
insert into participante (bolao_id, perfil_id, nome_curto, status, origem) values (:'b', :'caio', 'Caio C.', 'na_fila', 'app') returning id as pc \gset
insert into fila_entrada (bolao_id, participante_id, motivo, quantidade) values (:'b', :'pc', 'lotacao', 1);
select testes.entrar_servico();
select ok(interno.resumo_convite(:'cod')::text !~* '(phone|telefone|nome_completo|Bruno|Ana P|Caio|Secreto|\+55)', 'sem dado pessoal nem nomes');
select is(interno.resumo_convite(:'cod')->'contagens'->>'reservadas', '2', 'reservadas');
select is(interno.resumo_convite(:'cod')->'contagens'->>'participantes', '1', 'quem já está dentro');
select is(interno.resumo_convite(:'cod', :'bruno')->'minha_situacao'->>'cotas', '2', 'minhas cotas');
select is(interno.resumo_convite(:'cod', :'bruno')->'minha_situacao'->>'reserva_ativa_id', :'rb', 'minha reserva ativa');
select is(interno.resumo_convite(:'cod', :'bruno')->'minha_situacao'->>'aceite_versao', '1', 'aceite da versão 1');
select is(interno.resumo_convite(:'cod', :'caio')->'minha_situacao'->'fila'->>'posicao', '2', 'posição na fila só para o próprio');
select is(interno.resumo_convite(:'cod', :'ana')->'minha_situacao'->'fila'->>'posicao', '1', 'Ana é a 1ª');
-- revogado e coorganização não abrem convite de participação
select testes.sair();
update convite set revogado_em = now() where codigo = :'cod';
insert into convite (bolao_id, codigo, finalidade) values (:'b', 'COORGX12', 'coorganizacao');
select testes.entrar_servico();
select is(interno.resumo_convite(:'cod')->>'situacao', 'revogado', 'código revogado (L-22)');
select is(interno.resumo_convite('COORGX12')->>'situacao', 'inexistente', 'token de co-organização não vira convite');
select testes.sair();
update convite set revogado_em = null where codigo = :'cod';
update bolao set estado = 'cancelado' where id = :'b';
select testes.entrar_servico();
select is(interno.resumo_convite(:'cod')->'bolao'->>'estado', 'cancelado', 'mostra estado (L-23)');
select is(interno.resumo_convite(:'cod')->'combinados', null, 'sem combinados fora de aberto');
select is((select array_agg(k order by k) from jsonb_object_keys(interno.resumo_convite(:'cod')->'bolao') k), array['estado','fecha_em','nome'], 'só nome, estado e fecha_em');
-- rascunho não vaza
select testes.sair();
select testes.entrar_como(:'org');
select (public.criar_bolao('Rascunho Secreto', :'concurso_teste', 'ouro', 'f05-rasc-1')->>'codigo') as crasc \gset
select testes.entrar_servico();
select is(interno.resumo_convite(:'crasc')->>'situacao', 'inexistente', 'rascunho responde inexistente');
-- serviço da Edge: limite por IP (RF5: dez erros seguidos → 429, e depois até o código certo)
select testes.sair();
update bolao set estado = 'aberto' where id = :'b';
select testes.entrar_servico();
select is((select count(*)::int from generate_series(1, 10) g
            where public.servico_obter_convite('ERRADO' || g, null, 'iphash1')->>'situacao' = 'inexistente'), 10, '10 códigos errados → 404');
select is(public.servico_obter_convite('ERRADO11', null, 'iphash1')->>'situacao', 'limite', '11º → 429');
select is(public.servico_obter_convite(:'cod', null, 'iphash1')->>'situacao', 'limite', 'bloqueado também no código certo');
select is(public.servico_obter_convite(:'cod', null, 'iphash2')->>'situacao', 'ok', 'outro IP segue');
select testes.sair();
select testes.entrar_como(:'org');
select throws_ok(format('select public.servico_obter_convite(%L, null, %L)', :'cod', 'x'), '42501', null, 'cliente não chama o serviço');
select * from finish();
rollback;
