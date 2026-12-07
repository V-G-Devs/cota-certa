-- F16.10: modo automático só para organizador do beta com conexão ativa; publicar liga a chave à conexão.
begin;
\ir _apoio/F16_cenarios.psql
select plan(10);

create function testes.f16_rascunho(p_org uuid, p_campos jsonb) returns uuid language plpgsql as $$
declare v uuid;
begin
  perform testes.definir_claims(p_org);
  v := (public.criar_bolao('Bolão Auto', (select id from public.concurso where modalidade = 'teste_f04'),
        'floresta', 'f16-r-' || gen_random_uuid()::text) ->> 'bolao_id')::uuid;
  perform public.editar_rascunho(v, jsonb_build_object('cota_ct', 2500, 'total_cotas', 10, 'max_por_pessoa', 10,
    'chave_pix_tipo', 'celular', 'chave_pix', '+5511987654321', 'nome_recebedor', 'Carlos A. Silva') || p_campos);
  return v;
end $$;

-- meus_recursos: o cliente só sabe de si.
select testes.definir_claims(:'carlos');
select is(public.meus_recursos() ->> 'abacatepay_beta', 'false', 'recurso desligado');
select testes.f16_beta(true);
-- Os bolões de teste usam a modalidade teste_f04, que guarda as próprias flags.
select pg_temp.publicar_config_teste('{"abacatepay_beta": true}');
select testes.definir_claims(:'carlos');
select is(public.meus_recursos() ->> 'abacatepay_beta', 'false', 'ligado, mas fora do beta');
select throws_ok(format($$select testes.f16_rascunho(%L, '{"modo_pix": "automatico"}')$$, :'carlos'),
  'P0001', 'modo_pix_indisponivel', 'fora do beta não escolhe automático');

select interno.habilitar_beta_abacatepay(:'carlos', true, 'convite beta');
select testes.definir_claims(:'carlos');
select is(public.meus_recursos() ->> 'abacatepay_beta', 'true');

-- No beta, sem conexão ativa: rascunho aceita, publicação recusa.
select testes.f16_rascunho(:'carlos', '{"modo_pix": "automatico"}') as r1 \gset
select testes.definir_claims(:'carlos');
select throws_ok(format($$select public.publicar_bolao(%L, 'f16-pub-1')$$, :'r1'), 'P0001', 'conexao_inativa');

-- Com conexão ativa: publica e a chave vigente aponta para a conexão.
select interno.guardar_conexao_abacatepay(:'carlos', 'dev', 'abc_dev_chave_falsa',
  'seg_falso_32_caracteres_no_minimo', true, 'organizador') as conexao \gset
select interno.ativar_conexao_abacatepay(:'conexao', 'webh_1');
select testes.definir_claims(:'carlos');
select lives_ok(format($$select public.publicar_bolao(%L, 'f16-pub-2')$$, :'r1'));
select is((select conexao_id from public.chave_pix_historico where bolao_id = :'r1' and versao = 1), :'conexao'::uuid);
select interno.preparar_pagamento(testes.reservar(:'r1', :'bruno', 1), :'bruno', 'f16-mx') ->> 'pagamento_id' as pg \gset
select is((select modo from interno.contexto_cobranca(:'pg')), 'automatico', 'pagamento do bolão publicado sai no automático');

-- Simples continua sem conexão.
select testes.f16_rascunho(:'carlos', '{}') as r2 \gset
select testes.definir_claims(:'carlos');
select lives_ok(format($$select public.publicar_bolao(%L, 'f16-pub-3')$$, :'r2'));
select is((select conexao_id from public.chave_pix_historico where bolao_id = :'r2' and versao = 1), null::uuid);

select * from finish();
rollback;
