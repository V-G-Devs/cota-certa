begin;
\ir _apoio/F15_cenarios.psql
select plan(13);
select testes.definir_claims(:'bruno');
set local role authenticated;
select lives_ok(format($$select * from public.abrir_ocorrencia(%L,'denuncia_troca_pix','A chave mudou e o nome não bate.','denuncia-1')$$, :'b'), 'membro abre denúncia');
select protocolo as protocolo_denuncia from public.abrir_ocorrencia(:'b','denuncia_troca_pix','A chave mudou e o nome não bate.','denuncia-1') \gset
select is((select protocolo from public.listar_meus_protocolos(:'b')), :'protocolo_denuncia', 'mesma chave mantém um protocolo');
select is((select estado_publico from public.ler_protocolo(:'protocolo_denuncia')), 'Recebida', 'status público inicial');
select throws_ok(format($$select * from public.abrir_ocorrencia(%L,'denuncia_outro',' curto ','denuncia-2')$$, :'b'), 'P0001', 'relato_curto');
select throws_ok(format($$select * from public.abrir_ocorrencia(%L,'denuncia_outro',repeat('x',2001),'denuncia-2')$$, :'b'), 'P0001', 'relato_longo');
select throws_ok(format($$select * from public.abrir_ocorrencia(%L,'registro_nao_declarado','Relato com tamanho ok.','denuncia-3')$$, :'b'), 'P0001', 'tipo_invalido');
select lives_ok(format($$select * from generate_series(4,7) g cross join lateral public.abrir_ocorrencia(%L,'denuncia_outro','Relato número dois ok.','denuncia-'||g)$$, :'b'), 'mais quatro na hora');
select throws_ok(format($$select * from public.abrir_ocorrencia(%L,'denuncia_outro','Relato número seis ok.','denuncia-8')$$, :'b'), 'P0001', 'limite_denuncias');
reset role;
select testes.definir_claims(:'carlos');
set local role authenticated;
select is((select count(*) from public.listar_meus_protocolos(:'b')), 0::bigint, 'organizador não lista denúncias de outros');
select is((select count(*) from public.ler_protocolo(:'protocolo_denuncia')), 0::bigint, 'organizador não consulta protocolo de outro');
reset role;
select testes.definir_claims(:'estranho');
set local role authenticated;
select throws_ok(format($$select * from public.abrir_ocorrencia(%L,'denuncia_outro','Relato com tamanho ok.','denuncia-9')$$, :'b'), 'P0001', 'sem_permissao');
reset role;
select is((select count(*) from public.notificacao where destinatario_id = :'carlos'), 0::bigint, 'organizador não é avisado');
select is((select count(*) from public.evento_auditoria where bolao_id = :'b'), 0::bigint, 'fora da cadeia pública');
select * from finish();
rollback;
