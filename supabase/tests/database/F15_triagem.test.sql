begin;
\ir _apoio/F15_cenarios.psql
select plan(13);
insert into public.equipe_papel (perfil_id, papel, motivo)
values (:'gava', 'triagem', 'teste'), (:'bia', 'triagem', 'teste'), (:'zeca', 'triagem', 'teste');
select testes.dar_papel(:'b', :'bia', 'participante');
select interno.abrir_ocorrencia_sistema(:'b','registro_nao_declarado','critica','{"telefone":"5585999990000"}') as o \gset
update public.ocorrencia_privado set relato = 'Relato para a equipe' where ocorrencia_id = :'o';
set local role service_role;
select is(interno.triar_ocorrencia(:'gava', :'o', 1, 'em_triagem', :'gava', 'alta', 'conferir extrato', 'iniciar triagem'), 2, 'primeira decisão');
select throws_ok(format($$select interno.triar_ocorrencia(%L,%L,1,'em_analise',%L,'alta',null,'atrasada')$$,
  :'zeca', :'o', :'zeca'), 'P0001', 'versao_desatualizada', 'segundo operador não sobrescreve a versão');
select throws_ok(format($$select interno.triar_ocorrencia(%L,%L,2,'recebida',%L,'alta',null,'voltar')$$,
  :'gava', :'o', :'gava'), 'P0001', 'transicao_invalida');
select throws_ok(format($$select interno.ler_ocorrencia_equipe(%L,%L,'')$$, :'gava', :'o'), 'P0001', 'motivo_obrigatorio');
select is(interno.ler_ocorrencia_equipe(:'gava', :'o', 'triagem')->>'relato', 'Relato para a equipe', 'detalhe contém relato');
select ok(not (interno.ler_ocorrencia_equipe(:'gava', :'o', 'triagem')->'dados' ? 'telefone'), 'detalhe não inclui telefone estruturado');
select throws_ok(format($$select interno.ler_ocorrencia_equipe(%L,%L,'triagem')$$, :'bia', :'o'), 'P0001', 'conflito_interesse');
select throws_ok(format($$select interno.triar_ocorrencia(%L,%L,2,'em_analise',null,'alta',null,'triagem')$$,
  :'bia', :'o'), 'P0001', 'conflito_interesse');
select is((select count(*) from interno.listar_fila_ocorrencias(:'bia') where id = :'o'), 0::bigint, 'fila omite bolão com conflito');
select throws_ok(format($$select * from interno.listar_fila_ocorrencias(%L)$$, :'estranho'), 'P0001', 'sem_permissao');
reset role;
select is((select count(*) from public.ocorrencia_decisao where ocorrencia_id = :'o'), 1::bigint, 'só primeira decisão persistiu');
select is((select count(*) from public.auditoria_equipe where alvo_ref = :'o' and acao = 'ocorrencia_lida'), 2::bigint, 'leituras auditadas');
select ok(not has_function_privilege('authenticated', 'interno.ler_ocorrencia_equipe(uuid,uuid,text)', 'execute'), 'leitura só para serviço');
select * from finish();
rollback;
