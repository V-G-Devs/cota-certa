-- F05.7: cadastro manual pelo organizador (pessoa sem celular). Só organizador; aceite presencial.
-- Leituras de tabela como dono (testes.sair).
begin;
\ir _apoio/F05_cenarios.psql
select plan(14);
select pg_temp.usuario('org') as org \gset
select pg_temp.aceitar_termos(:'org');
select testes.entrar_como(:'org');
select pg_temp.bolao_aberto(:'org') as b \gset
select public.configurar_aprovacao(:'b', true);
select public.reservar_presencial(:'b', 'Dona Cida Ramos', 2, true, 'm1') as r \gset
select is(public.reservar_presencial(:'b', 'Dona Cida Ramos', 2, true, 'm1')->>'reserva_id', :'r'::jsonb->>'reserva_id', 'toque duplo devolve a mesma reserva');
select is(:'r'::jsonb->'numeros', '[1, 2]'::jsonb, 'menores números livres, mesmo com aprovação ligada');
select testes.sair();
select is((select origem from participante where id = (:'r'::jsonb->>'participante_id')::uuid), 'presencial', 'origem presencial');
select is((select perfil_id from participante where id = (:'r'::jsonb->>'participante_id')::uuid), null, 'sem telefone verificado');
select is((select nome_curto from participante where id = (:'r'::jsonb->>'participante_id')::uuid), 'Dona R.', 'nome curto (primeiro nome + inicial do último)');
select is((select tipo from evento_auditoria where bolao_id = :'b' order by seq desc limit 1), 'cota_cadastrada_pelo_organizador', 'evento');
select ok((select dados_publicaveis::text from evento_auditoria where bolao_id = :'b' and tipo = 'cota_cadastrada_pelo_organizador') !~ 'Cida', 'evento sem nome');
select is((select a.origem || ':' || a.declarou_18::text from aceite_combinado a where a.participante_id = (:'r'::jsonb->>'participante_id')::uuid), 'presencial:true', 'aceite presencial com 18+');
select is((select a.hash from aceite_combinado a where a.participante_id = (:'r'::jsonb->>'participante_id')::uuid),
  (select hash from combinado_versao where bolao_id = :'b' and versao = 1), 'aceite com o hash JCS da versão');
select testes.entrar_como(:'org');
select throws_ok(format('select public.reservar_presencial(%L, %L, 5, true, %L)', :'b', 'Seu Zé', 'm2'), 'P0001', 'limite_por_pessoa');
select throws_ok(format('select public.reservar_presencial(%L, %L, 1, false, %L)', :'b', 'Seu Zé', 'm4'), 'P0001', 'declaracao_18_obrigatoria');
select testes.entrar_como(pg_temp.participante_apto('bruno'));
select throws_ok(format('select public.reservar_presencial(%L, %L, 1, true, %L)', :'b', 'X', 'm3'), 'P0001', 'sem_permissao');
select testes.sair();
select pg_temp.participante_apto('gil') as gil \gset
insert into bolao_papel (bolao_id, perfil_id, papel, ativo) values (:'b', :'gil', 'coorganizador', true);
select testes.entrar_como(:'gil');
select throws_ok(format('select public.reservar_presencial(%L, %L, 1, true, %L)', :'b', 'X', 'm5'), 'P0001', 'sem_permissao', 'co-organizador não cadastra');
select testes.sair();
update bolao set fecha_em = now() - interval '1 minute' where id = :'b';
select testes.entrar_como(:'org');
select throws_ok(format('select public.reservar_presencial(%L, %L, 1, true, %L)', :'b', 'Seu Zé', 'm6'), 'P0001', 'prazo_encerrado');
select * from finish();
rollback;
