-- F05.5: lista de espera por ordem de chegada, oferta de 6 h e aceite parcial (L-26, D-14.7).
-- Leituras de tabela como dono (testes.sair): notificacao não é lida pelo service_role.
begin;
\ir _apoio/F05_cenarios.psql
select plan(24);
-- bolão de 40 cotas com 40 reservadas; Ana (quer 3) e Bia (quer 1) na fila, nessa ordem
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org', 40, 4) as b \gset
select testes.sair();
select codigo as cod from convite where bolao_id = :'b' and finalidade = 'participacao' \gset
select pg_temp.participante_apto('ana') as ana \gset
select pg_temp.participante_apto('bia') as bia \gset
-- com cotas livres não há fila
select testes.entrar_como(:'ana');
select throws_ok(format('select public.entrar_fila(%L, 3, %L, true, 1)', :'cod', 'Ana Paula'), 'P0001', 'ha_vagas', 'com cota livre não entra na fila');
select testes.sair();
select pg_temp.lotar(:'b');
select testes.entrar_como(:'ana');
select public.entrar_fila(:'cod', 3, 'Ana Paula', true, 1) as fila_ana \gset
select (:'fila_ana'::jsonb->>'fila_id') as fa \gset
select is(:'fila_ana'::jsonb->>'motivo', 'lotacao', 'motivo lotação');
select is((:'fila_ana'::jsonb->>'posicao')::int, 1, 'Ana é a 1ª');
select throws_ok(format('select public.entrar_fila(%L, 3, %L, true, 1)', :'cod', 'Ana Paula'), 'P0001', 'ja_na_fila');
select throws_ok(format('select public.entrar_fila(%L, 5, %L, true, 1)', :'cod', 'Ana Paula'), 'P0001', 'ja_na_fila', 'repetição não muda o pedido');
select testes.entrar_como(:'bia');
select throws_ok(format('select public.entrar_fila(%L, 5, %L, true, 1)', :'cod', 'Bia'), 'P0001', 'limite_por_pessoa', 'fila respeita o máximo por pessoa');
select is((public.entrar_fila(:'cod', 1, 'Bia', true, 1)->>'posicao')::int, 2, 'Bia é a 2ª');
select testes.sair();
select is((select status from participante where perfil_id = :'ana'), 'na_fila', 'participante na fila');
select is((select count(*)::int from aceite_combinado a join participante p on p.id = a.participante_id where p.perfil_id = :'ana'), 1, 'aceite gravado na entrada da fila');
select ok((select string_agg(dados_publicaveis::text, ' ') from evento_auditoria where bolao_id = :'b' and tipo = 'fila_entrada') !~ '(Ana|Bia)', 'evento da fila sem nome');
select ok(not has_function_privilege('authenticated', 'interno.ofertar_vaga(uuid)', 'EXECUTE')
  and has_function_privilege('service_role', 'interno.ofertar_vaga(uuid)', 'EXECUTE'), 'ofertar_vaga só pelo serviço');
select pg_temp.liberar(:'b', 2);                 -- duas cotas voltam a livre
select testes.entrar_servico();
select is(interno.ofertar_vaga(:'b'), 2, 'oferta 2');
select testes.sair();
select is((select quantidade from fila_entrada where id = :'fa'), 2, 'Ana recebe 2 de 3 (parcial)');
select is((select count(*)::int from public.notificacao where destinatario_id = :'ana' and tipo = 'vaga_lista_espera'), 1, 'aviso da vaga pela F14.1');
select is((select estado from fila_entrada where participante_id = (select id from participante where perfil_id = :'bia')), 'aguardando', 'Bia espera');
select testes.entrar_como(:'ana');
select lives_ok(format('select public.aceitar_oferta_vaga(%L, 1, 1, null, %L)', :'fa', 'o1'), 'Ana aceita 1');
select testes.sair();
select is((select estado from fila_entrada where participante_id = (select id from participante where perfil_id = :'bia')), 'ofertada', 'a sobra vai para Bia');
select is((select count(*)::int from cota c join participante p on p.id = c.titular_id where p.perfil_id = :'ana' and c.estado = 'reservada'), 1, 'Ana ficou com 1 cota');
select testes.entrar_como(:'ana');
select throws_ok(format('select public.aceitar_oferta_vaga(%L, 1, 1, null, %L)', :'fa', 'o2'), 'P0001', 'oferta_inexistente');
select testes.entrar_como(:'bia');
select throws_ok(format('select public.aceitar_oferta_vaga(%L, 1, 1, null, %L)', :'fa', 'o3'), 'P0001', 'oferta_inexistente', 'oferta de outra pessoa não existe para mim');
select testes.entrar_servico();
update fila_entrada set oferta_ate = now() - interval '1 minute' where estado = 'ofertada';
select is(interno.ofertar_vaga(:'b'), 0, 'ninguém mais na fila');
select testes.sair();
select is((select estado from fila_entrada where participante_id = (select id from participante where perfil_id = :'bia')), 'expirada', 'oferta de 6 h vence');
-- Review Focus 3: quem já tem 3 de 4 recebe no máximo 1
update cota set estado = 'reservada', titular_id = (select id from participante where bolao_id = :'b' and nome_curto = 'Apoio L.')
 where bolao_id = :'b' and estado = 'livre';
select pg_temp.participante_apto('caio') as caio \gset
select testes.entrar_como(:'caio');
select (public.entrar_fila(:'cod', 4, 'Caio', true, 1)->>'fila_id') as fc \gset
select testes.sair();
update cota set titular_id = (select id from participante where perfil_id = :'caio')
 where bolao_id = :'b' and numero in (1, 2, 3);
select pg_temp.liberar(:'b', 3);
select testes.entrar_servico();
select interno.ofertar_vaga(:'b');
select testes.sair();
select is((select quantidade from fila_entrada where id = :'fc'), 1, 'RF3: com 3 de 4, a oferta é de 1');
-- sair da fila devolve a vaga para a rodada seguinte
select testes.entrar_como(:'caio');
select public.sair_da_fila(:'fc');
select testes.sair();
select is((select estado from fila_entrada where id = :'fc'), 'cancelada', 'sair da fila cancela a entrada');
select * from finish();
rollback;
