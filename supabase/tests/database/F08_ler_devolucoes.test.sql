-- F08.7: public.ler_devolucoes por papel (organizador vê todas, titular vê só as próprias,
-- co-organizador recebe sem_permissao, nenhuma linha traz telefone).
begin;
\ir _apoio/F08_cenarios.psql
select plan(6);

select pg_temp.bolao_fechavel(6, 4, 2, 2500) as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select perfil_id as coorganizador from public.bolao_papel where bolao_id = :'bolao' and papel = 'coorganizador' and ativo limit 1 \gset

set local cota.ambiente = 'teste';
set local cota.agora = '2026-12-30 18:00:00-03';
select interno.fechar_bolao_servico(:'bolao');
set local cota.agora = '2026-12-30 20:00:00-03';
select interno.finalizar_conciliacao(:'bolao');

select id as p1, titular_perfil_id as titular_p1 from public.pagamento where bolao_id = :'bolao' and estado = 'verificacao_pendente' order by id limit 1 \gset
select id as p2 from public.pagamento where bolao_id = :'bolao' and estado = 'verificacao_pendente' order by id offset 1 limit 1 \gset

-- Abre 2 devoluções via achei_pix (uma para cada pagamento)
set local cota.agora = '2026-12-30 20:10:00-03';
select testes.entrar_como(:'organizador');
select public.conciliar_pagamentos_manuais(
  :'bolao',
  jsonb_build_array(
    jsonb_build_object('pagamento_id', :'p1', 'decisao', 'achei_pix'),
    jsonb_build_object('pagamento_id', :'p2', 'decisao', 'achei_pix')
  ),
  'f08-ler-dev-k1'
);

-- Organizador vê 2 linhas
select is(
  jsonb_array_length(public.ler_devolucoes(:'bolao')),
  2,
  'organizador vê 2 devoluções'
);

-- Nenhuma linha traz telefone (LGPD D-14.3)
select ok(
  not (public.ler_devolucoes(:'bolao')::text ~* 'telefone|celular|\+55'),
  'nenhuma linha de ler_devolucoes traz telefone'
);

-- Campos esperados presentes
select ok(
  (public.ler_devolucoes(:'bolao') -> 0) ?& array['ajuste_id', 'cota_numero', 'titular_nome_curto', 'tipo', 'valor_devido_ct', 'valor_devolvido_ct', 'estado'],
  'campos de ler_devolucoes completos'
);

-- Titular de P1 vê apenas 1 linha (a própria)
select testes.entrar_como(:'titular_p1');
select is(
  jsonb_array_length(public.ler_devolucoes(:'bolao')),
  1,
  'titular vê apenas a própria devolução'
);

-- Co-organizador recebe sem_permissao
select testes.entrar_como(:'coorganizador');
select throws_ok(
  format($$ select public.ler_devolucoes(%L) $$, :'bolao'),
  'P0001', 'sem_permissao',
  'co-organizador recebe sem_permissao'
);

-- Não membro recebe sem_permissao
select testes.sair();
select testes.criar_usuario(pg_temp.proximo_telefone(), 'Fora F08') as fora \gset
select testes.entrar_como(:'fora');
select throws_ok(
  format($$ select public.ler_devolucoes(%L) $$, :'bolao'),
  'P0001', 'sem_permissao',
  'não membro recebe sem_permissao'
);

select * from finish();
rollback;
