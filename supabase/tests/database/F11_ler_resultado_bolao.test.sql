-- F11.8: public.ler_resultado_bolao (projeção para G01 e G02, RLS/papel, provisório/oficial,
-- resumo §8.3, teria_acertado e registro_nao_declarado).
begin;
\ir _apoio/F11_cenarios.psql
select plan(13);

select testes.cenario_bolao('registrado', testes.jogos_casos_8_3(), '{1,2,3,5}') as id \gset b_
select testes.perfil('estranho') as id \gset est_
select testes.perfil('bia') as id \gset bia_

-- (a) visitante e perfil de outro bolão recusados
select testes.entrar_anonimo();
select throws_ok(
  format($$ select public.ler_resultado_bolao(%L) $$, :'b_id'),
  '42501', null, 'anon não tem execute em ler_resultado_bolao'
);

select testes.entrar_como(:'est_id');
select throws_ok(
  format($$ select public.ler_resultado_bolao(%L) $$, :'b_id'),
  'P0001', 'sem_permissao', 'perfil fora do bolão recebe sem_permissao'
);

-- (b) antes do resultado: resultado é null e contagem.jogos_registrados = 4
select testes.entrar_como(:'bia_id');
select is(
  public.ler_resultado_bolao(:'b_id') -> 'resultado',
  'null'::jsonb,
  'antes do resultado, campo resultado é null'
);
select is(
  (public.ler_resultado_bolao(:'b_id') -> 'contagem' ->> 'jogos_registrados')::int,
  4,
  'contagem.jogos_registrados = 4'
);
-- PGX-422: o G02 usa o nome no "Avisar o grupo".
select is(
  public.ler_resultado_bolao(:'b_id') ->> 'nome_bolao',
  (select nome from public.bolao where id = :'b_id'),
  'devolve o nome do bolão'
);
select is(
  (public.ler_resultado_bolao(:'b_id') -> 'contagem' ->> 'jogos_nao_registrados')::int,
  1,
  'contagem.jogos_nao_registrados = 1'
);

-- (c) com provisório: resultado.estado = provisorio (divergente/substituido nunca aparecem)
select testes.entrar_servico();
select testes.resultado_provisorio(0) as id \gset rp_
select interno.aplicar_resultado(:'b_id', :'rp_id', testes.conferencia_esperada_8_3(:'b_id'));

select testes.entrar_como(:'bia_id');
select is(
  public.ler_resultado_bolao(:'b_id') -> 'resultado' ->> 'estado',
  'provisorio',
  'mostra provisório antes do oficial'
);

-- (d) com oficial: resumo = {sena:1, quina:16, quadra:31}, jogo 4 teria_acertado=true, jogo 5 corrigido=true
select testes.entrar_servico();
select (interno.propor_resultado(testes.concurso(0), 'manual', '{4,10,17,29,44,55}', '{}', null, testes.operador('ana'))).id as id \gset ro_
select interno.confirmar_resultado(:'ro_id', testes.operador('bia'), '{4,10,17,29,44,55}', '{}');
select interno.aplicar_resultado(:'b_id', :'ro_id', testes.conferencia_esperada_8_3(:'b_id'));

select testes.entrar_como(:'bia_id');
select is(
  public.ler_resultado_bolao(:'b_id') -> 'resultado' ->> 'estado',
  'oficial',
  'mostra oficial depois da dupla confirmação'
);
select is(
  public.ler_resultado_bolao(:'b_id') -> 'resumo',
  '{"sena":1,"quina":16,"quadra":31}'::jsonb,
  'resumo oficial bate com §8.3 (1 sena, 16 quinas, 31 quadras)'
);
select is(
  (select elem ->> 'teria_acertado'
     from jsonb_array_elements(public.ler_resultado_bolao(:'b_id') -> 'jogos') elem
    where (elem ->> 'ordem')::int = 4),
  'true',
  'jogo 4 não registrado aparece como teria_acertado = true'
);
select is(
  (select elem ->> 'corrigido'
     from jsonb_array_elements(public.ler_resultado_bolao(:'b_id') -> 'jogos') elem
    where (elem ->> 'ordem')::int = 5),
  'true',
  'jogo 5 corrigido aparece com corrigido = true'
);

-- (e) bolão com registro_nao_declarado_em: registro_nao_declarado = true e jogos = []
select testes.sair();
select testes.cenario_bolao('montado_nao_declarado', testes.jogos_casos_8_3(), '{}') as id \gset n_
select testes.entrar_como(:'bia_id');
select is(
  (public.ler_resultado_bolao(:'n_id') ->> 'registro_nao_declarado')::boolean,
  true,
  'bolão sem registro declarado marca registro_nao_declarado = true'
);
select is(
  public.ler_resultado_bolao(:'n_id') -> 'jogos',
  '[]'::jsonb,
  'bolão sem registro declarado devolve jogos = []'
);

select * from finish();
rollback;
