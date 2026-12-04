begin;
\ir _apoio/F15_cenarios.psql
select plan(13);
insert into public.equipe_papel (perfil_id, papel, db_role, motivo)
values (:'gava', 'moderacao', 'eq_gava', 'teste'), (:'bia', 'moderacao', 'eq_bia', 'teste');
select testes.dar_papel(:'b', :'bia', 'participante');
select interno.abrir_ocorrencia_sistema(:'b','registro_nao_declarado','alta','{}') as o \gset
select protocolo as p from public.ocorrencia where id = :'o' \gset
-- O postgres local não pode trocar session_user. Associe o login da sessão a cada operador.
grant cota_equipe to postgres with inherit true;
update public.equipe_papel set db_role = session_user::text where perfil_id = :'bia' and papel = 'moderacao';
select throws_ok(format($$select public.decidir_suspensao(%L,'bolao',%L,'aplicar',null,'Revisão')$$, :'p', :'b'),
  'P0001', 'conflito_interesse', 'moderador participante não suspende o bolão');
update public.equipe_papel set db_role = 'eq_bia' where perfil_id = :'bia' and papel = 'moderacao';
update public.equipe_papel set db_role = session_user::text where perfil_id = :'gava' and papel = 'moderacao';
select isnt(public.decidir_suspensao(:'p','bolao',:'b','aplicar',null,'Revisão da chave'), null::uuid, 'moderador aplica suspensão');
select ok(public.suspensao_ativa('bolao', :'b', 'reserva'), 'bloqueia reserva');
select ok(not public.suspensao_ativa('bolao', :'b', 'selar'), 'protege selo');
select throws_ok(format($$select public.decidir_suspensao(%L,'bolao',%L,'aplicar',array['reserva'],'De novo')$$, :'p', :'b'),
  'P0001','ja_suspenso');
select throws_ok(format($$select public.decidir_suspensao(%L,'bolao',%L,'aplicar',array['selar'],'Revisão')$$, :'p', :'b'),
  'P0001','acao_protegida');
select ok(public.suspensao_ativa('bolao', :'b', 'convite'), 'convite bloqueado');
select is((select tipo from public.evento_auditoria where bolao_id = :'b' order by seq desc limit 1), 'suspensao_aplicada');
select ok((select dados_publicaveis::text from public.evento_auditoria where bolao_id = :'b' order by seq desc limit 1) not like '%Revisão%', 'motivo fora da cadeia pública');
select is((select count(*) from public.notificacao where destinatario_id = :'carlos' and tipo = 'suspensao_aplicada'), 1::bigint, 'aviso ao afetado');
select isnt(public.decidir_suspensao(:'p','bolao',:'b','revogar',null,'Revisão concluída'), null::uuid, 'revoga sem apagar aplicação');
select ok(not public.suspensao_ativa('bolao', :'b', 'reserva'), 'revogação libera reserva');
set local role authenticated;
select throws_ok(format($$select public.decidir_suspensao(%L,'bolao',%L,'revogar',null,'Revisão')$$, :'p', :'b'),
  '42501', null, 'aplicativo não tem a RPC');
reset role;
select * from finish();
rollback;
