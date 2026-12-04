begin;
\ir _apoio/F15_cenarios.psql
select plan(10);
grant cota_equipe to postgres with inherit true;
insert into public.equipe_papel (perfil_id, papel, db_role, motivo)
values (:'gava', 'configuracao', session_user::text, 'teste'),
       (:'bia', 'configuracao', 'eq_bia', 'teste');
select testes.criar_bolao(:'carlos','rascunho','Rascunho de configuração') as rascunho \gset
select id as v1, vigencia as vigencia_v1 from public.config_loteria where modalidade = 'megasena' and versao = 1 \gset
select public.propor_configuracao('megasena',1,'{"aliquota_ir_bp":2900}',now(),'Revisão do IR') as a \gset
select public.propor_configuracao('megasena',1,'{"preco_base_ct":700}',now(),'Revisão de preço') as b_pendente \gset
select throws_ok(format($$select public.publicar_configuracao(%L,'Revisto')$$, :'a'),
  'P0001','revisao_exige_outro_operador');
update public.equipe_papel set db_role = 'eq_gava' where perfil_id = :'gava' and papel = 'configuracao';
update public.equipe_papel set db_role = session_user::text where perfil_id = :'bia' and papel = 'configuracao';
select isnt(public.publicar_configuracao(:'a','Conferido'), null::uuid, 'segunda operadora publica');
select is((select max(versao) from public.config_loteria where modalidade = 'megasena'), 2);
select is((public.config_vigente(:'b')).id, :'v1'::uuid, 'aberto mantém a versão congelada');
select is((public.config_vigente(:'rascunho')).versao, 2, 'rascunho vê a nova versão');
select is((select vigencia from public.config_loteria where id = :'v1'), :'vigencia_v1'::tstzrange, 'linha original fica intacta');
select throws_ok(format($$select public.publicar_configuracao(%L,'De novo')$$, :'a'), 'P0001','proposta_ja_publicada');
select throws_ok(format($$select public.publicar_configuracao(%L,'Conferido')$$, :'b_pendente'), 'P0001','versao_desatualizada');
select public.propor_configuracao('megasena',2,'{"prazo_resgate_dias":91}',now() + interval '24 hours','Prazo') as futura \gset
select isnt(public.publicar_configuracao(:'futura','Conferido'), null::uuid, 'publica versão não sensível com vigência futura');
select is((public.config_vigente(:'rascunho')).versao, 2, 'config futura ainda não vale para rascunho');
select * from finish();
rollback;
