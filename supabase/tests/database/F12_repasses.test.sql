begin;
\ir _apoio/F12_cenarios.psql
select plan(18);
select testes.bolao_rateavel(3) as bolao \gset
select organizador_id as org from public.bolao where id = :'bolao' \gset
select testes.perfil('bia') as bia \gset
select testes.rateio_final(:'bolao', 100) as rateio \gset
select testes.entrar_como(:'org');
select public.confirmar_rateio(:'bolao', :'rateio', 'confirmar-repasses');
select testes.sair();
select pp.id as premio from public.premio_participante pp join public.participante p on p.id = pp.participante_id
  where pp.rateio_id = :'rateio' and p.perfil_id = :'bia' \gset
select pp.id as premio_org from public.premio_participante pp join public.participante p on p.id = pp.participante_id
  where pp.rateio_id = :'rateio' and p.perfil_id = :'org' \gset
select testes.arquivo_premio(:'bolao', 'comprovante_repasse') as prova,
  testes.arquivo_premio(:'bolao', 'comprovante_repasse') as nova_prova,
  testes.arquivo_premio(:'bolao', 'comprovante_repasse') as prova_org \gset

select testes.entrar_como(:'bia');
select throws_ok(format('select public.declarar_repasse(%L,%L,%L)', :'premio', :'prova', 'declarar-bia'),
  'P0001', 'sem_permissao', 'participante não declara envio');
select testes.sair();
select testes.entrar_como(:'org');
select throws_ok(format('select public.declarar_repasse(%L,null,%L)', :'premio', 'declarar-bia'),
  'P0001', 'comprovante_obrigatorio', 'envio exige comprovante');
select is((select estado from public.declarar_repasse(:'premio', :'prova', 'declarar-bia')),
  'enviado', 'organizador registra envio');
select is((select estado from public.declarar_repasse(:'premio', :'prova', 'declarar-bia')),
  'enviado', 'repetição não envia outro aviso');
select throws_ok(format('select public.confirmar_recebimento(%L)', :'premio'),
  'P0001', 'sem_permissao', 'organizador não confirma pelo participante');
select is((select estado from public.declarar_repasse(:'premio_org', :'prova_org', 'declarar-org')),
  'enviado', 'organizador pode registrar o próprio repasse');
select is((select estado from public.confirmar_recebimento(:'premio_org')),
  'recebido', 'organizador pode confirmar o próprio prêmio');
select testes.sair();

select testes.entrar_como(:'bia');
select is((select count(*) from public.arquivo where id = :'prova'), 1::bigint, 'dono vê o próprio comprovante');
select is((select count(*) from public.arquivo where id = :'prova_org'), 0::bigint, 'outro comprovante é privado');
select throws_ok(format('select public.contestar_repasse(%L,%L)', :'premio', 'ok'),
  'P0001', 'motivo_invalido', 'motivo curto é recusado');
select is((select estado from public.contestar_repasse(:'premio', 'Não entrou na minha conta')),
  'contestado', 'participante contesta');
select is((select estado from public.contestar_repasse(:'premio', 'Não entrou na minha conta')),
  'contestado', 'repetir a mesma contestação devolve o mesmo repasse');
select testes.entrar_servico();
select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao'
  and tipo = 'repasse_contestado' and dados_publicaveis->>'premio_participante_id' = :'premio'),
  1::bigint, 'repetição não gera outro evento');
select testes.entrar_como(:'bia');
select throws_ok(format('select public.contestar_repasse(%L,%L)', :'premio', 'Outro motivo qualquer'),
  'P0001', 'estado_invalido', 'nova contestação só depois de novo envio');
select testes.sair();

select testes.entrar_como(:'org');
select is((select estado from public.declarar_repasse(:'premio', :'nova_prova', 'declarar-novo')),
  'enviado', 'organizador registra novo envio com novo comprovante');
select testes.sair();
select testes.entrar_como(:'bia');
select is((select estado from public.confirmar_recebimento(:'premio')), 'recebido', 'participante confirma');
select is((select estado from public.confirmar_recebimento(:'premio')), 'recebido', 'repetição retorna mesmo repasse');
select testes.sair();

select is((select count(*) from public.evento_auditoria where bolao_id = :'bolao'
  and tipo = 'premio_recebido' and dados_publicaveis->>'premio_participante_id' = :'premio'),
  1::bigint, 'um evento para dois toques em Recebi');
select * from finish();
rollback;
