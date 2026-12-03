-- F08 (revisão): o Broadcast `fechamento` vai no canal privado `bolao:<id>` (montar_jogos e selar).
-- Canal privado só entrega a quem passa na política de `realtime.messages`; sem ela a E02 nunca
-- recebe a candidata nova e não recarrega sozinha (Review Focus 4). Membros recebem; quem não é
-- membro, não.
begin;
\ir _apoio/F08_cenarios.psql
select plan(4);

select pg_temp.bolao_fechavel(2, 2, 0, 2500) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select pa.perfil_id as participante from public.participante pa
 where pa.bolao_id = :'bolao' and pa.nome_curto = 'Pago 1' \gset
select testes.criar_usuario(pg_temp.proximo_telefone(), 'Estranho') as estranho \gset

select realtime.send(jsonb_build_object('versao', 1), 'fechamento', 'bolao:' || :'bolao', true);
select set_config('realtime.topic', 'bolao:' || :'bolao', true);

select testes.entrar_como(:'organizador');
select is((select count(*) from realtime.messages where topic = 'bolao:' || :'bolao' and extension = 'broadcast'),
  1::bigint, 'organizador recebe o broadcast do canal privado do bolão');
select testes.entrar_como(:'participante');
select is((select count(*) from realtime.messages where topic = 'bolao:' || :'bolao' and extension = 'broadcast'),
  1::bigint, 'participante recebe');
select testes.entrar_como(:'estranho');
select is((select count(*) from realtime.messages where topic = 'bolao:' || :'bolao' and extension = 'broadcast'),
  0::bigint, 'quem não é membro não recebe');
select testes.sair();
select set_config('realtime.topic', 'bolao:nao-e-uuid', true);
select testes.entrar_como(:'organizador');
select lives_ok($$ select count(*) from realtime.messages $$, 'tópico malformado não quebra a política');
select testes.sair();

select * from finish();
rollback;
