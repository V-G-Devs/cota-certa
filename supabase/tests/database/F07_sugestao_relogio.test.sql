-- F08 (revisão, item 3): o prazo das sugestões é o mesmo relógio do fechamento (`interno.agora()`).
-- Com `now()` o prazo de salvar_sugestao ficava fora do relógio de teste e podia divergir do
-- fechamento (o job fecha por interno.agora(); a sugestão aceitava por now()).
begin;
\ir _apoio/F07_cenarios.psql
select plan(4);

select testes.bolao_sugestoes() as c \gset
select (:'c'::jsonb ->> 'bolao')::uuid as bolao,
       (:'c'::jsonb ->> 'perfil_a')::uuid as perfil_a \gset
select fecha_em from public.bolao where id = :'bolao' \gset

set local cota.ambiente = 'teste';

-- Relógio do servidor um minuto depois do fechamento (o relógio real ainda está um dia antes).
select set_config('cota.agora', (:'fecha_em'::timestamptz + interval '1 minute')::text, true);
select testes.entrar_como(:'perfil_a');
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{1,2,3}'),
  'P0001', 'sugestoes_encerradas', 'depois do fechamento pelo relógio do servidor recusa');
select is((public.ler_resumo_sugestoes(:'bolao') ->> 'posso_sugerir')::boolean, false,
  'resumo também usa o relógio do servidor');

-- Um minuto antes do fechamento: aceita.
select set_config('cota.agora', (:'fecha_em'::timestamptz - interval '1 minute')::text, true);
select lives_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{1,2,3}'),
  'antes do fechamento aceita');
select is((public.ler_resumo_sugestoes(:'bolao') ->> 'posso_sugerir')::boolean, true,
  'resumo permite sugerir antes do fechamento');
select testes.sair();

select * from finish();
rollback;
