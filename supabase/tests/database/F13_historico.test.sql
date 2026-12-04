begin;
\ir _apoio/F11_cenarios.psql
select plan(13);
select testes.cenario_bolao('montado', testes.jogos_virada(), '{}') as bolao \gset
select organizador_id as organizador from public.bolao where id = :'bolao' \gset
select public.registrar_evento(:'bolao', 'teste_historico', :'organizador', jsonb_build_object('ordem', n))
  from generate_series(1, 120) n;
select public.registrar_evento(:'bolao', 'resultado_confirmado', testes.operador('operadora f13'),
  '{"concurso":3100}') as evento_equipe \gset
select public.registrar_evento(:'bolao', 'repasse_contestado', null,
  '{"motivo":"contate a Bia em +55 69 90000-0099","comprovante_id":"dado privado"}') as ultimo \gset
select testes.entrar_como(testes.perfil('bia'));
select public.ler_historico(:'bolao') as primeira \gset
select is(jsonb_array_length(:'primeira'::jsonb->'eventos'), 50, 'primeira pagina');
select is((:'primeira'::jsonb->>'proximo_antes_seq')::bigint, :'ultimo'::bigint - 49, 'cursor exclusivo');
select public.ler_historico(:'bolao', (:'primeira'::jsonb->>'proximo_antes_seq')::bigint) as segunda \gset
select is((:'segunda'::jsonb #>> '{eventos,0,seq}')::bigint, :'ultimo'::bigint - 50, 'segunda pagina continua');
select is(:'primeira'::jsonb #>> '{eventos,49,hash_anterior_hex}', :'segunda'::jsonb #>> '{eventos,0,hash_hex}', 'elo entre paginas');
select is(:'primeira'::jsonb #>> '{eventos,2,papel_ator}', 'organizador', 'papel do ator');
select is((select e->>'papel_ator' from jsonb_array_elements(:'primeira'::jsonb->'eventos') e
  where (e->>'seq')::bigint = :'evento_equipe'::bigint), 'equipe', 'ator da equipe nao vira participante');
select ok(:'primeira' !~ 'ator_ref|comprovante_id|\+55|contate a Bia', 'historico sem dados pessoais');
select throws_ok('select dados_publicaveis from public.evento_auditoria', '42501', null, 'dados brutos protegidos');
select throws_ok(format('select public.ler_historico(%L, null, 0)', :'bolao'), 'P0001', 'limite_invalido', 'limite menor');
select throws_ok(format('select public.ler_historico(%L, null, 201)', :'bolao'), 'P0001', 'limite_invalido', 'limite maior');
select testes.sair();
select ok(not exists (
  select 1 from jsonb_array_elements(:'primeira'::jsonb->'eventos') j join public.evento_auditoria e
    on e.bolao_id = :'bolao' and e.seq = (j->>'seq')::bigint
  where j->>'hash_hex' <> encode(extensions.digest(e.hash_anterior || convert_to(
    interno.evento_canonico(e.bolao_id, e.seq, e.tipo, e.ator_ref, e.ocorrido_em, e.dados_publicaveis), 'UTF8'), 'sha256'), 'hex')
), 'hash publicado confere com o evento canonico');
select is(interno.primeira_quebra_cadeia(:'bolao'), null::bigint, 'cadeia integra desde a origem');
select testes.entrar_como(testes.perfil('visitante f13'));
select throws_ok(format('select public.ler_historico(%L)', :'bolao'), 'P0001', 'sem_permissao', 'nao membro');
select * from finish();
rollback;
