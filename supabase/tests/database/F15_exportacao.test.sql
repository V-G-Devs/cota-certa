begin;
\ir _apoio/F15_cenarios.psql
\ir _apoio/F08_cenarios.psql
select plan(9);
grant cota_equipe to postgres with inherit true;
insert into public.equipe_papel (perfil_id, papel, db_role, motivo)
values (:'gava', 'privacidade', session_user::text, 'teste');
select pg_temp.bolao_fechavel(3, 2, 1, 2500) as exportado \gset
select perfil_id as titular from public.participante where bolao_id = :'exportado' and nome_curto like 'Pago %' \gset
select u.phone as outro_fone from public.participante p join public.perfil pf on p.perfil_id = pf.id
  join auth.users u on pf.auth_id = u.id where p.bolao_id = :'exportado' and p.perfil_id <> :'titular' \gset
select interno.autorizar_exportacao_titular(:'titular') as protocolo \gset
select interno.exportar_dados_titular(:'protocolo', :'titular') as dados \gset
select is(jsonb_array_length(:'dados'::jsonb -> 'boloes'), 1, 'exporta vínculo do titular');
select is(jsonb_array_length(:'dados'::jsonb #> '{boloes,0,cotas}'), 2, 'exporta duas cotas próprias');
select is(jsonb_array_length(:'dados'::jsonb #> '{boloes,0,pagamentos}'), 1, 'exporta apenas o pagamento do titular');
select ok(strpos(:'dados', :'outro_fone') = 0 and not (:'dados'::jsonb #> '{boloes,0,pagamentos,0}' ? 'comprovante_id'),
  'sem telefone de terceiros ou referência a comprovante');
select throws_ok(format($$select interno.exportar_dados_titular(%L,%L)$$, :'protocolo', :'bruno'),
  'P0001','protocolo_inexistente','protocolo escopado ao titular autorizado');
select throws_ok(format($$select interno.exportar_dados_titular('OC-0000-0000',%L)$$, :'titular'),
  'P0001','protocolo_inexistente');
select is((select acao from public.auditoria_equipe order by seq desc limit 1), 'exportacao_gerada');
update public.ocorrencia set criada_em = now() - interval '16 days' where protocolo = :'protocolo';
select throws_ok(format($$select interno.exportar_dados_titular(%L,%L)$$, :'protocolo', :'titular'),
  'P0001','protocolo_inexistente','autorização expirada');
select ok(not has_function_privilege('authenticated','interno.exportar_dados_titular(text,uuid)','execute'), 'cliente sem acesso');
select * from finish();
rollback;
