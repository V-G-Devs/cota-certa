-- PGX-402: correções da revisão da F16 (S9, S10, S11, S13).
begin;
\ir _apoio/F16_cenarios.psql
select plan(11);

-- S9: o backoff não estoura int na 31ª falha; o teto de 60 min vale.
insert into public.entrada_webhook (provedor, ambiente, conta_ref, evento_ref, digest, tipo, estado, tentativas)
values ('abacatepay', 'dev', 'c-s9', 'ev-s9', decode(repeat('cd', 32), 'hex'), 'transparent.completed', 'erro', 31)
returning id as e31 \gset
select lives_ok(format($$select interno.marcar_entrada_webhook(%L, 'erro', 'x')$$, :'e31'), 'S9: 32ª falha não estoura');
select ok((select proxima_tentativa_em between now() + interval '59 minutes' and now() + interval '61 minutes'
             from public.entrada_webhook where id = :'e31'), 'S9: teto de 60 min');

-- S10: rascunho automático sem conexão pode ser cancelado (expiração); publicar revalida o convite.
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
select testes.f16_beta(true);
select pg_temp.publicar_config_teste('{"abacatepay_beta": true}');
select interno.habilitar_beta_abacatepay(:'carlos', true, 'convite beta');
select testes.f16_rascunho(:'carlos', '{"modo_pix": "automatico"}') as r1 \gset
select testes.sair();
select lives_ok(format($$update public.bolao set estado = 'cancelado', cancelado_motivo = 'rascunho_expirado',
  config_versao_id = (public.config_vigente(id)).id where id = %L$$, :'r1'), 'S10: expirar rascunho sem conexão');

select testes.f16_rascunho(:'carlos', '{"modo_pix": "automatico"}') as r2 \gset
select testes.sair();
select interno.guardar_conexao_abacatepay(:'carlos', 'dev', 'abc_dev_chave_falsa',
  'seg_falso_32_caracteres_no_minimo', true, 'organizador') as conexao \gset
select interno.ativar_conexao_abacatepay(:'conexao', 'webh_1');
select interno.habilitar_beta_abacatepay(:'carlos', false, 'convite revogado');
select testes.definir_claims(:'carlos');
select throws_ok(format($$select public.publicar_bolao(%L, 'f16-s10-pub')$$, :'r2'), 'P0001', 'modo_pix_indisponivel',
  'S10: convite revogado depois da escolha bloqueia a publicação');
select testes.sair();
select interno.habilitar_beta_abacatepay(:'carlos', true, 'convite de volta');

-- S13: reserva inexistente e reserva alheia respondem igual.
select testes.criar_usuario('+5569999991609', 'Estranho S13') as estranho \gset
-- :b passa ao automático com a conexão ativa que o :carlos já tem.
update public.bolao set modo_pix = 'automatico' where id = :'b';
update public.chave_pix_historico set conexao_id = :'conexao'
 where bolao_id = :'b' and vigente_desde is not null and vigente_ate is null;
select testes.f16_pagamento_auto(:'b', :'bruno', 1, 'pix_s11_ok') as pg_ok \gset
select reserva_id as r_ok from public.pagamento where id = :'pg_ok' \gset
select testes.entrar_como(:'estranho');
select throws_ok(format($$select public.estado_pagamento_reserva(%L)$$, :'r_ok'), 'P0001', 'reserva_inexistente',
  'S13: reserva alheia');
select throws_ok(format($$select public.estado_pagamento_reserva(%L)$$, gen_random_uuid()), 'P0001', 'reserva_inexistente',
  'S13: reserva que não existe');
select testes.sair();

-- S11: o estado diz se as cotas entraram no jogo e se há devolução pendente.
select interno.aplicar_pagamento_verificado('pix_s11_ok', 2500, 80, now(), null);
select testes.f16_pagamento_auto(:'b', :'bruno', 1, 'pix_s11_fora') as pg_fora \gset
select reserva_id as r_fora from public.pagamento where id = :'pg_fora' \gset
select testes.fechar(:'b', now() + interval '2 hours');
select conciliacao_ate as ate from public.bolao where id = :'b' \gset
select is(interno.aplicar_pagamento_verificado('pix_s11_fora', 2500, 80, :'ate'::timestamptz + interval '1 minute', null),
  'fora_do_prazo');
select testes.entrar_como(:'bruno');
select is(public.estado_pagamento_reserva(:'r_ok') ->> 'alocado', 'true', 'S11: no jogo');
select is(public.estado_pagamento_reserva(:'r_ok') ->> 'devolucao_pendente', 'false');
select is(public.estado_pagamento_reserva(:'r_fora') ->> 'alocado', 'false', 'S11: fora do prazo não entra no jogo');
select is(public.estado_pagamento_reserva(:'r_fora') ->> 'devolucao_pendente', 'true', 'S11: devolução pendente');
select testes.sair();

select * from finish();
rollback;
