-- F12 integração: rateio e repasses chamados como os papéis reais (anon, authenticated de cada
-- papel do bolão) e paridade do maior resto do banco com vetores/rateio.json (TS e Dart usam o mesmo).
begin;
\ir _apoio/F12_cenarios.psql
select plan(23);

-- ---------------------------------------------------------------------------------------------
-- Paridade com vetores/rateio.json (casos copiados; o pgTAP não lê arquivos). Mesma regra de
-- ratearLiquido/estimarRateio do domínio TS e do port Dart: maior resto, desempate pelo número.
create function pg_temp.faixas(p_total bigint, p_cotas int)
returns jsonb language sql as $$
  select jsonb_agg(jsonb_build_object('de', de, 'ate', ate, 'valorCt', valor_ct) order by de)
  from (
    select min(c.numero) as de, max(c.numero) as ate, r.valor_ct
    from interno.ratear_maior_resto_sql(p_total, testes.cotas_peso1(p_cotas)) r
    join jsonb_to_recordset(testes.cotas_peso1(p_cotas)) c(cota_id uuid, numero int, peso int) using (cota_id)
    group by r.valor_ct
  ) f;
$$;
select is(pg_temp.faixas(84000, 36),
  '[{"de":1,"ate":12,"valorCt":2334},{"de":13,"ate":36,"valorCt":2333}]', 'vetor: estimativa de 30% sobre o bruto');
select is(pg_temp.faixas(70001, 36),
  '[{"de":1,"ate":17,"valorCt":1945},{"de":18,"ate":36,"valorCt":1944}]', 'vetor: IR truncado na estimativa');
select is(pg_temp.faixas(83999, 36),
  '[{"de":1,"ate":11,"valorCt":2334},{"de":12,"ate":36,"valorCt":2333}]', 'vetor: líquido informado 83.999');
select is(pg_temp.faixas(60000000001, 36),
  '[{"de":1,"ate":25,"valorCt":1666666667},{"de":26,"ate":36,"valorCt":1666666666}]', 'vetor: prêmio grande');
select is(pg_temp.faixas(0, 2), '[{"de":1,"ate":2,"valorCt":0}]', 'vetor: líquido zero');
select is((select jsonb_agg(jsonb_build_object('numero', c.numero, 'valorCt', r.valor_ct, 'ordemResto', r.ordem_resto)
    order by c.numero)
  from interno.ratear_maior_resto_sql(100, '[
    {"cota_id":"00000000-0000-4000-8000-000000000003","numero":3,"peso":1},
    {"cota_id":"00000000-0000-4000-8000-000000000001","numero":1,"peso":1},
    {"cota_id":"00000000-0000-4000-8000-000000000002","numero":2,"peso":1}]') r
  join (values ('00000000-0000-4000-8000-000000000001'::uuid, 1), ('00000000-0000-4000-8000-000000000002'::uuid, 2),
    ('00000000-0000-4000-8000-000000000003'::uuid, 3)) c(cota_id, numero) using (cota_id)),
  '[{"numero":1,"valorCt":34,"ordemResto":1},{"numero":2,"valorCt":33,"ordemResto":2},
    {"numero":3,"valorCt":33,"ordemResto":3}]', 'vetor: titular com as cotas 1 e 3 (entrada fora de ordem)');

-- ---------------------------------------------------------------------------------------------
-- Cenário: Org tem as cotas 1 e 3, Bia a cota 2; Caio participa sem cota; Co é co-organizador.
select testes.bolao_rateavel(3) as bolao \gset
select organizador_id as org from public.bolao where id = :'bolao' \gset
select testes.perfil('bia') as bia, testes.perfil('Caio F12i') as caio, testes.perfil('Co F12i') as co \gset
select testes.dar_papel(:'bolao', :'caio', 'participante');
insert into public.participante (bolao_id, perfil_id, nome_curto, status, origem)
values (:'bolao', :'caio', 'Caio', 'ativo', 'app');
select testes.dar_papel(:'bolao', :'co', 'coorganizador');
select testes.rateio_final(:'bolao', 100) as rateio \gset

select testes.entrar_anonimo();
select throws_ok(format('select public.ler_rateio(%L)', :'bolao'), '42501', null, 'anon não lê o rateio');
select testes.sair();

select testes.entrar_como(:'co');
select throws_ok(format('select public.confirmar_rateio(%L,%L,%L)', :'bolao', :'rateio', 'co-confirma'),
  'P0001', 'sem_permissao', 'co-organizador não confirma o rateio (D-13.29)');
select testes.sair();

select testes.entrar_como(:'org');
select public.confirmar_rateio(:'bolao', :'rateio', 'confirmar-integracao');
select testes.sair();
select pp.id as premio_bia from public.premio_participante pp join public.participante p on p.id = pp.participante_id
  where pp.rateio_id = :'rateio' and p.perfil_id = :'bia' \gset
select pp.id as premio_org from public.premio_participante pp join public.participante p on p.id = pp.participante_id
  where pp.rateio_id = :'rateio' and p.perfil_id = :'org' \gset
select testes.arquivo_premio(:'bolao', 'comprovante_repasse') as prova \gset

-- Tabelas do prêmio só pelas RPCs.
select testes.entrar_como(:'bia');
select throws_ok('select count(*) from public.premio_participante', '42501', null,
  'participante não lê premio_participante direto');
select throws_ok('select count(*) from public.premio_cota', '42501', null, 'participante não lê premio_cota direto');
select throws_ok('select count(*) from public.rateio', '42501', null, 'participante não lê rateio direto');
select throws_ok(format('update public.premio_participante set estado = %L', 'recebido'), '42501', null,
  'participante não altera repasse direto');
-- Bia vê só o próprio prêmio; nada do repasse do organizador.
select is((public.ler_rateio(:'bolao') #>> '{meu_premio,valor_ct}')::bigint, 33::bigint, 'meu prêmio é só o meu');
select ok(position(:'premio_org' in public.ler_rateio(:'bolao')::text) = 0, 'repasse de outro não aparece');
select testes.sair();

select testes.entrar_como(:'co');
select throws_ok(format('select public.declarar_repasse(%L,%L,%L)', :'premio_bia', :'prova', 'co-declara'),
  'P0001', 'sem_permissao', 'co-organizador não declara envio (D-13.29)');
select throws_ok(format('select public.ler_repasses(%L)', :'bolao'), 'P0001', 'sem_permissao',
  'co-organizador não vê chaves e telefones');
select testes.sair();

select testes.entrar_como(:'org');
select public.declarar_repasse(:'premio_bia', :'prova', 'org-declara');
select testes.sair();

-- Outro participante não age sobre o repasse de Bia nem vê o comprovante dele.
select testes.entrar_como(:'caio');
select throws_ok(format('select public.confirmar_recebimento(%L)', :'premio_bia'), 'P0001', 'sem_permissao',
  'outro participante não toca Recebi pelo dono');
select throws_ok(format('select public.contestar_repasse(%L,%L)', :'premio_bia', 'Não chegou nada'),
  'P0001', 'sem_permissao', 'outro participante não contesta pelo dono');
select is((select count(*) from public.arquivo where id = :'prova'), 0::bigint,
  'comprovante do repasse de Bia é invisível a Caio');
select is(public.ler_rateio(:'bolao') -> 'meu_premio', 'null'::jsonb, 'participante sem cota não tem prêmio');
select testes.sair();

select testes.entrar_como(:'bia');
select is((select count(*) from public.arquivo where id = :'prova'), 1::bigint, 'destinatário vê o comprovante');
select testes.sair();

-- ---------------------------------------------------------------------------------------------
-- Review Focus: cota transferida antes do sorteio — o titular antigo não aparece em "Quem recebe quanto".
select testes.bolao_rateavel(3) as transf \gset
select organizador_id as org_t from public.bolao where id = :'transf' \gset
select testes.perfil('Dani F12i') as dani \gset
select testes.dar_papel(:'transf', :'dani', 'participante');
insert into public.participante (bolao_id, perfil_id, nome_curto, status, origem)
values (:'transf', :'dani', 'Dani', 'ativo', 'app') returning id as dani_part \gset
update public.cota set titular_id = :'dani_part' where bolao_id = :'transf' and numero = 2;
select testes.rateio_final(:'transf', 100) as rateio_t \gset
select testes.entrar_como(:'org_t');
select public.confirmar_rateio(:'transf', :'rateio_t', 'confirmar-transf');
select testes.sair();
select testes.entrar_como(:'bia');
select is((select jsonb_agg(x ->> 'nome_curto' order by x ->> 'nome_curto')
  from jsonb_array_elements(public.ler_rateio(:'transf') -> 'por_participante') x),
  '["Dani", "Org"]'::jsonb, 'Quem recebe quanto: novo titular, sem o antigo');
select is(public.ler_rateio(:'transf') -> 'meu_premio', 'null'::jsonb, 'titular antigo não tem prêmio');
select testes.sair();

select * from finish();
rollback;
