-- F03.3: documentos legais — seed v1, imutabilidade, retorno das RPCs e casos de borda (unitário).
begin;
\ir _apoio/F03_cenarios.psql
select plan(17);
select testes.criar_usuario('+5569999990002', 'Bruno Lima') as bruno \gset
-- seed v1 (D-14.5) com os pontos obrigatórios
select is((select count(*) from public.documento_legal where versao = 1 and obrigatorio)::int, 2, 'termos e política v1');
select ok((select bool_and(hash = extensions.digest(conteudo, 'sha256')) from public.documento_legal), 'hash = sha256(conteudo)');
select ok((select conteudo ilike '%não recebe%dinheiro%' and conteudo ilike '%18 anos%' and conteudo ilike '%/privacidade/excluir-conta%'
  from public.documento_legal where tipo = 'termos_uso' and versao = 1), 'termos: dinheiro fora do app, 18+, exclusão');
select ok((select conteudo ilike '%controlador%' and conteudo ilike '%telefone%' and conteudo ilike '%Participante removido%'
  from public.documento_legal where tipo = 'politica_privacidade' and versao = 1), 'política: controlador, telefone, identidade removida (D-14.3)');
-- imutável
select throws_ok($$ update public.documento_legal set titulo = 'x' $$, 'P0001', 'documento_imutavel');
select throws_ok($$ delete from public.documento_legal $$, 'P0001', 'documento_imutavel');
select throws_ok($$ insert into public.documento_legal (tipo, versao, titulo, conteudo, hash, publicado_em)
  values ('termos_uso', 9, 't', 'a', extensions.digest('b', 'sha256'), now()) $$, 'P0001', 'documento_hash_invalido');
-- documento com publicação futura não é vigente
insert into public.documento_legal (tipo, versao, titulo, conteudo, hash, publicado_em)
values ('politica_privacidade', 2, 'Política', 'futura', extensions.digest('futura', 'sha256'), now() + interval '1 day');
select is((select versao from public.ler_documentos_vigentes() where tipo = 'politica_privacidade'), 1, 'publicação futura não vale ainda');
select ok((select hash_hex ~ '^[0-9a-f]{64}$' from public.ler_documentos_vigentes() where tipo = 'termos_uso'), 'hash_hex em hexadecimal');
-- retorno e aceito
select testes.entrar_como(:'bruno');
select is(jsonb_array_length(public.registrar_aceites_conta('{"termos_uso":1,"politica_privacidade":1}', true)->'aceites'), 2, 'devolve os dois aceites');
select is((select bool_and(aceito) from public.ler_documentos_vigentes()), true, 'depois do aceite, aceito = true');
select ok((select bool_and(aceito_em is not null) from public.ler_documentos_vigentes()), 'aceito_em para o modo leitura da X03');
select is((select origem from public.aceite_conta limit 1), 'web', 'origem web');
select throws_ok($$ select public.registrar_aceites_conta(null, true) $$, 'P0001', 'aceite_incompleto');
select testes.sair();
select is((select count(*) from public.aceite_conta where perfil_id = :'bruno' and declarou_18)::int, 2, 'um aceite por documento, com 18+');
-- conta_apta sem perfil não lança
select is(interno.conta_apta(null), false, 'perfil nulo → false');
select throws_ok(format($$ select interno.exigir_conta_apta(%L) $$, gen_random_uuid()), 'P0001', 'perfil_inexistente');
select * from finish();
rollback;
