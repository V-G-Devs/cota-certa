begin;
set local cota.ambiente = 'teste';
\ir _apoio/F13_cenarios.psql
select plan(19);

select pg_temp.bolao_fechavel(4, 2, 1, 1200) as consulta \gset
insert into public.verificacao_cota(cota_id, reserva_id, token_hash)
select id, reserva_id, extensions.digest('token-' || numero, 'sha256')
from public.cota where bolao_id = :'consulta' and reserva_id is not null;
set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'consulta') as fechamento \gset
set local cota.agora = '2026-12-30 20:00:00-03';
select interno.finalizar_conciliacao(:'consulta') as conciliacao \gset
update public.bolao set registro_nao_declarado_em = interno.agora(), nome = 'Nome privado +55 69 90000-0099'
where id = :'consulta';
update public.verificacao_cota vc set revogado_em = interno.agora()
from public.cota c where c.id = vc.cota_id and c.bolao_id = :'consulta' and c.numero = 2;

select pg_temp.lista_vetor() as lista_vetor \gset
set local cota.agora = '2026-12-30T23:04:00Z';
select interno.selar('00000000-0000-0000-0000-000000000001', :'lista_vetor', 'manual') as selo \gset

select testes.cenario_bolao('montado', testes.jogos_virada(), '{}') as colide1,
       testes.cenario_bolao('montado', testes.jogos_virada(), '{}') as colide2 \gset
select encode(hash,'hex') as hash1 from public.lista_jogos where bolao_id = :'colide1' \gset

select testes.bolao_rateavel(3) as premiado \gset
select organizador_id as org_premiado from public.bolao where id = :'premiado' \gset
select testes.rateio_final(:'premiado', 100) as rateio \gset
select testes.entrar_como(:'org_premiado');
select public.confirmar_rateio(:'premiado', :'rateio', 'confirmar-f13') as confirmado \gset
select testes.sair();
update public.rateio set confirmado_em = now() - interval '6 days' where id = :'rateio';
select testes.entrar_como(testes.perfil('bia'));
select is(public.ler_transparencia(:'premiado') #>> '{alertas,repasses_atrasados}', '2', 'alerta agregado de repasses atrasados');
select testes.sair();
select encode(hash, 'hex') as hash_premiado from public.lista_jogos where bolao_id = :'premiado' \gset

select testes.entrar_servico();
select interno.verificacao_por_token(extensions.digest('token-1', 'sha256')) as paga \gset
select is(:'paga'::jsonb #>> '{cota,situacao}', 'paga_incluida', 'cota paga incluiu');
select is(interno.verificacao_por_token(extensions.digest('token-2', 'sha256')), '{"cota":{"situacao":"inativa"}}'::jsonb, 'inativa sem dados de bolao');
select is(interno.verificacao_por_token(extensions.digest('token-3', 'sha256')) #>> '{cota,situacao}', 'ficou_de_fora', 'cota excluida na conciliacao');
select is(:'paga'::jsonb #>> '{bolao,registro_nao_declarado}', 'true', 'alerta publico');
select is(:'paga'::jsonb #>> '{bolao,cotas_pagas}', '2', 'so a contagem de pagas');
select ok(:'paga' !~ 'nome|privado|\+55|valor_ct|telefone|storage_key', 'privacidade do payload');
select is(interno.verificacao_por_token(extensions.digest('inventado', 'sha256')), null::jsonb, 'token inventado');
select is(interno.verificacao_por_selo('A3F9-77C2')->>'ambiguo', 'true', 'colisao exige hash completo');
select is(jsonb_array_length(interno.verificacao_por_selo('A3F9-77C2')->'opcoes'), 3, 'tres opcoes');
select is(interno.verificacao_por_selo('A3F9-77C2', :'hash1') #>> '{lista,hash_hex}', :'hash1', 'hash seleciona uma lista');
select is(interno.verificacao_por_selo('FFFF-FFFF', :'hash1'), null::jsonb, 'codigo divergente recusado');
select interno.verificacao_por_selo('C028-3EBE') as vetor \gset
select is(:'vetor'::jsonb #>> '{lista,hash_hex}', 'c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541', 'vetor F01');
select is(encode(extensions.digest(:'vetor'::jsonb #>> '{lista,canonica}', 'sha256'), 'hex'),
  :'vetor'::jsonb #>> '{lista,hash_hex}', 'canonica publicada confere');
select ok(not has_function_privilege('anon', 'interno.verificacao_por_token(bytea)', 'EXECUTE'), 'anon nao executa RPC interna');
select ok(not has_function_privilege('authenticated', 'interno.verificacao_por_selo(text,text)', 'EXECUTE'), 'cliente nao executa RPC interna');
select interno.verificacao_por_selo('A3F9-77C2', :'hash_premiado')->'rateio' as prova \gset
select is(:'prova'::jsonb->>'resto', '1', 'expõe apenas o resto do rateio');
select is(:'prova'::jsonb->'parcelas', '[{"peso":1,"parcela_normalizada":1,"ordem_resto":1},{"peso":1,"parcela_normalizada":0,"ordem_resto":2},{"peso":1,"parcela_normalizada":0,"ordem_resto":3}]'::jsonb, 'parcelas reduzidas pelo quociente');
select ok(:'prova' !~ '100|valor_ct|titular|cota_id|participante', 'sem valor integral ou dados individuais no rateio');
select * from finish();
rollback;
