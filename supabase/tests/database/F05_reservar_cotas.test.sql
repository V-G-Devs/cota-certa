-- F05.4: reservar_cotas (atômica, idempotente), aceite dos combinados com hash JCS e token da cota.
-- Leituras de tabela como dono (testes.sair): o cliente não lê as tabelas da fase.
begin;
\ir _apoio/F05_cenarios.psql
select plan(36);
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org', 40, 4) as b \gset
select testes.sair();
select codigo as cod from convite where bolao_id = :'b' and finalidade = 'participacao' \gset
select pg_temp.participante_apto('bruno') as bruno \gset
select testes.entrar_como(:'bruno');
select public.reservar_cotas(:'cod', 2, 'Bruno Lima', null, true, 1, 'r1') as r \gset
select is((:'r'::jsonb->>'total_ct')::bigint, 5000::bigint, '2 x R$ 25');
select is(:'r'::jsonb->'numeros', '[1, 2]'::jsonb, 'menores números livres');
select is((:'r'::jsonb->>'bolao_id'), :'b', 'devolve o bolão');
select is(public.reservar_cotas(:'cod', 2, 'Bruno Lima', null, true, 1, 'r1')->>'reserva_id', :'r'::jsonb->>'reserva_id', 'RF4: toque duplo devolve a mesma reserva');
select throws_ok(format('select public.reservar_cotas(%L, 3, %L, null, true, 1, %L)', :'cod', 'Bruno Lima', 'r1'), 'P0001', 'idempotencia_conflito', 'mesma chave com outro pedido');
select is((public.listar_meus_boloes()->'itens'->0->>'papel'), 'participante', 'bolão aparece em Seus bolões como participante');
select testes.sair();
select is((select expira_em from reserva where id = (:'r'::jsonb->>'reserva_id')::uuid), (select criada_em from reserva where id = (:'r'::jsonb->>'reserva_id')::uuid) + interval '48 hours', '48 h');
select is((select count(*)::int from cota where bolao_id = :'b' and estado = 'reservada'), 2, 'RF4: sem alocação dupla');
select is((select nome_curto from participante where perfil_id = :'bruno'), 'Bruno L.', 'nome curto');
select is((select nome_completo from participante_privado pp join participante p on p.id = pp.participante_id where p.perfil_id = :'bruno'), 'Bruno Lima', 'nome completo só no privado');
select is((select a.hash from public.aceite_combinado a join public.participante p on p.id = a.participante_id where p.perfil_id = :'bruno'),
  extensions.digest(convert_to(interno.jcs((select conteudo from public.combinado_versao where bolao_id = :'b' and versao = 1)), 'UTF8'), 'sha256'),
  'aceite guarda o hash JCS da versão');
select is((select a.declarou_18 and a.origem = 'app' from public.aceite_combinado a join public.participante p on p.id = a.participante_id where p.perfil_id = :'bruno'), true, 'aceite com 18+ pelo app');
select is((select count(*)::int from verificacao_cota v join cota c on c.id = v.cota_id where c.bolao_id = :'b' and v.revogado_em is null), 2, 'um token por cota');
select is((select v.token_hash from verificacao_cota v join cota c on c.id = v.cota_id where c.bolao_id = :'b' and c.numero = 1),
  extensions.digest(interno.token_verificacao_cota((select id from cota where bolao_id = :'b' and numero = 1)), 'sha256'),
  'token_hash = sha256(token HMAC)');
select is(interno.token_verificacao_cota((select id from cota where bolao_id = :'b' and numero = 1)) ~ '^[0-9a-f]{64}$', true, 'token em hex');
select interno.revogar_verificacao_cota((select id from cota where bolao_id = :'b' and numero = 1));
select is(interno.token_verificacao_cota((select id from cota where bolao_id = :'b' and numero = 1)), null, 'token revogado não vale mais');
select ok(not has_function_privilege('authenticated', 'interno.token_verificacao_cota(uuid)', 'EXECUTE')
  and has_function_privilege('service_role', 'interno.token_verificacao_cota(uuid)', 'EXECUTE'), 'token só pelo serviço');
select is((select count(*)::int from bolao_papel where bolao_id = :'b' and perfil_id = :'bruno' and papel = 'participante' and ativo), 1, 'papel participante na primeira reserva');
select ok((select dados_publicaveis::text from evento_auditoria where bolao_id = :'b' and tipo = 'cotas_reservadas' limit 1) !~ 'Bruno', 'evento sem nome');
select is((select count(*)::int from evento_auditoria where bolao_id = :'b' and tipo = 'combinados_aceitos'), 1, 'evento do aceite');
select testes.entrar_como(:'bruno');
select throws_ok(format('select public.reservar_cotas(%L, 3, %L, null, true, 1, %L)', :'cod', 'Bruno Lima', 'r2'), 'P0001', 'limite_por_pessoa');
select lives_ok(format('select public.reservar_cotas(%L, 2, %L, %L, true, 1, %L)', :'cod', 'Bruno Lima', 'Mari', 'r3'), 'soma até 4 (L-27)');
select testes.sair();
select is((select count(*)::int from reserva r join participante p on p.id = r.participante_id where p.perfil_id = :'bruno'), 2, 'prazo próprio: reserva nova');
select is((select nota_compartilhamento from cota where bolao_id = :'b' and numero = 3), 'Mari', 'cota dividida guarda só a nota');
select pg_temp.participante_apto('ana') as ana \gset
select testes.entrar_como(:'ana');
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, false, 1, %L)', :'cod', 'Ana', 'a1'), 'P0001', 'declaracao_18_obrigatoria');
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, null, %L)', :'cod', 'Ana', 'a1'), 'P0001', 'combinados_nao_aceitos');
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 2, %L)', :'cod', 'Ana', 'a1'), 'P0001', 'combinados_desatualizados');
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', ' ', 'a1'), 'P0001', 'nome_obrigatorio');
select throws_ok(format('select public.reservar_cotas(%L, 0, %L, null, true, 1, %L)', :'cod', 'Ana', 'a1'), 'P0001', 'quantidade_invalida');
-- RF1 (sequencial): 1 livre, Ana leva, Caio recebe cotas_esgotadas; a corrida real está em concorrencia/F05_ultima_cota.sh
select testes.sair();
update cota set estado = 'reservada', titular_id = (select id from participante where perfil_id = :'bruno') where bolao_id = :'b' and numero between 5 and 39;
select testes.entrar_como(:'ana');
select lives_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Ana Paula', 'a2'), 'RF1: Ana pega a última');
select pg_temp.participante_apto('caio') as caio \gset
select testes.entrar_como(:'caio');
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Caio', 'c1'), 'P0001', 'cotas_esgotadas', 'RF1: o outro recebe cotas_esgotadas');
-- RF2: perto do fechamento vence no fechamento (L-08)
select testes.sair();
update cota set estado = 'livre', reserva_id = null, titular_id = null where bolao_id = :'b' and numero = 39;
update bolao set fecha_em = now() + interval '10 hours' where id = :'b' returning fecha_em as fecha \gset
select testes.entrar_como(:'caio');
select is((public.reservar_cotas(:'cod', 1, 'Caio', null, true, 1, 'c2')->>'expira_em')::timestamptz, :'fecha'::timestamptz, 'RF2: vence no fechamento');
select testes.sair();
update bolao set fecha_em = now() - interval '1 minute' where id = :'b';
select testes.entrar_como(:'bruno');
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Bruno', 'r9'), 'P0001', 'prazo_encerrado');
-- limite de participantes: 50 por bolão (reconciliação, item 24)
select testes.sair();
update bolao set fecha_em = now() + interval '1 day' where id = :'b';
update cota set estado = 'livre', reserva_id = null, titular_id = null where bolao_id = :'b' and numero = 38;
insert into public.participante (bolao_id, nome_curto, status, origem)
  select :'b', 'Extra ' || g, 'ativo', 'presencial'
  from generate_series(1, 50 - (select count(*)::int from public.participante where bolao_id = :'b')) g;
select testes.entrar_como(pg_temp.participante_apto('davi'));
select throws_ok(format('select public.reservar_cotas(%L, 1, %L, null, true, 1, %L)', :'cod', 'Davi', 'd1'), 'P0001', 'limite_participantes');
-- reaceite depois de nova versão dos combinados (D-14.4)
select testes.entrar_como(:'org');
select public.versionar_combinados(:'b', '{"formato":"equilibrado"}');
select testes.entrar_como(:'bruno');
select throws_ok(format('select public.aceitar_combinados(%L, 1, true)', :'b'), 'P0001', 'combinados_desatualizados');
select is((public.aceitar_combinados(:'b', 2, true)->>'versao')::int, 2, 'reaceite da versão 2');
select * from finish();
rollback;
