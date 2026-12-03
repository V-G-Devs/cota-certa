-- F11 (revisão, integração TS <-> SQL): a conferência de cada jogo no banco
-- (interno.contagens_jogo, usada por aplicar_resultado) dá o mesmo resultado que conferirJogo/
-- conferirLista do domínio TS sobre os vetores de vetores/conferencia.json (vetor é contrato).
-- Valores copiados de vetores/conferencia.json versão 1.
begin;
select plan(9);

select is(interno.contagens_jogo('{4,10,17,29,1,2}', '{4,10,17,29,44,55}'),
  '{"acertos":4,"sena":0,"quina":0,"quadra":1}'::jsonb, 'vetor: jogo simples 4 acertos');
select is(interno.contagens_jogo('{4,10,17,29,44,1,2,3}', '{4,10,17,29,44,55}'),
  '{"acertos":5,"sena":0,"quina":3,"quadra":15}'::jsonb, 'vetor: jogo de 8 com 5 acertos');
select is(interno.contagens_jogo('{4,10,17,29,44,55,1,2}', '{4,10,17,29,44,55}'),
  '{"acertos":6,"sena":1,"quina":12,"quadra":15}'::jsonb, 'vetor: jogo de 8 com sena');
select is(interno.contagens_jogo('{4,10,17,22,44,55}', '{4,10,17,29,44,55}'),
  '{"acertos":5,"sena":0,"quina":1,"quadra":0}'::jsonb, 'vetor: correção documentada jogo 05');
select is(interno.contagens_jogo('{4,10,17,1,2,3}', '{4,10,17,29,44,55}'),
  '{"acertos":3,"sena":0,"quina":0,"quadra":0}'::jsonb, 'vetor: três acertos não premia');

-- vetor "lista": totais só dos registrados; o omitido vai para "teria acertado"
select is(
  (select jsonb_build_object(
            'sena', sum((c ->> 'sena')::int) filter (where reg),
            'quina', sum((c ->> 'quina')::int) filter (where reg),
            'quadra', sum((c ->> 'quadra')::int) filter (where reg))
     from (values ('{4,10,17,22,44,55}'::smallint[], true),
                  ('{4,10,17,22,44,55}'::smallint[], false),
                  ('{4,10,17,29,44,1,2,3}'::smallint[], true)) v(dz, reg),
          lateral (select interno.contagens_jogo(v.dz, '{4,10,17,29,44,55}') c) x),
  '{"sena":0,"quina":4,"quadra":15}'::jsonb, 'vetor lista: totais dos registrados');

select throws_ok($$ select interno.contagens_jogo('{1,2,3,4,5,6}', '{1,2,3,4,5}') $$,
  'P0001', 'dezenas_invalidas', 'vetor inválido: sorteadas com 5 dezenas');
select throws_ok($$ select interno.contagens_jogo('{1,2,3,4,5,61}', '{4,10,17,29,44,55}') $$,
  'P0001', 'dezenas_invalidas', 'vetor inválido: dezena 61');
select throws_ok($$ select interno.contagens_jogo('{1,1,3,4,5,6}', '{4,10,17,29,44,55}') $$,
  'P0001', 'dezenas_invalidas', 'vetor inválido: dezena repetida');

select * from finish();
rollback;
