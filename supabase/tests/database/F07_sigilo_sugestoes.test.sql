-- F07 revisão: sigilo das sugestões depois do fechamento (Review Focus 1, L-33), sugestão de quem
-- recebeu a devolução continua gravada (Review Focus 3, L-34) e RPCs fechadas para anon.
begin;
\ir _apoio/F07_cenarios.psql
select plan(11);

select testes.bolao_sugestoes() as c \gset
select (:'c'::jsonb ->> 'bolao')::uuid as bolao,
       (:'c'::jsonb ->> 'organizador')::uuid as organizador,
       (:'c'::jsonb ->> 'coorganizador')::uuid as coorganizador,
       (:'c'::jsonb ->> 'perfil_a')::uuid as perfil_a,
       (:'c'::jsonb ->> 'perfil_f')::uuid as perfil_f \gset

-- RF3 (L-34): F desistiu e recebeu a devolução; a sugestão continua gravada, só sai da contagem.
select ok(
  exists (
    select 1
      from public.sugestao s
      join public.participante p on p.id = s.participante_id
     where s.bolao_id = :'bolao' and p.perfil_id = :'perfil_f' and s.dezenas = '{1,2,3}'
  ),
  'RF3: sugestão de F continua gravada depois da devolução'
);

-- F continua lendo a própria linha (RLS do próprio participante), mesmo fora da contagem.
select testes.entrar_como(:'perfil_f');
select is((select count(*)::int from public.sugestao), 1, 'F lê a própria sugestão');
select is(public.ler_resumo_sugestoes(:'bolao') -> 'minha', 'null'::jsonb, 'F sem cota paga não recebe minha no resumo');

-- RF1 depois do fechamento: organizador e co-organizador continuam sem ver sugestões individuais.
select testes.sair();
select testes.definir_estado(:'bolao', 'fechado');

select testes.entrar_como(:'organizador');
select is((select count(*)::int from public.sugestao), 0, 'RF1: organizador não lê sugestões por select depois do fechamento');
select is(public.ler_resumo_sugestoes(:'bolao') -> 'minha', 'null'::jsonb, 'RF1: organizador sem minha depois do fechamento');
select ok(
  not exists (
    select 1
      from jsonb_array_elements(public.ler_resumo_sugestoes(:'bolao') -> 'ranking') x,
           jsonb_object_keys(x) k
     where k not in ('dezena', 'votos')
  ),
  'RF1: ranking só traz dezena e votos, nunca quem sugeriu'
);

select testes.entrar_como(:'coorganizador');
select is((select count(*)::int from public.sugestao), 0, 'RF1: co-organizador não lê sugestões por select depois do fechamento');
select is(public.ler_resumo_sugestoes(:'bolao') -> 'minha', 'null'::jsonb, 'RF1: co-organizador sem minha depois do fechamento');

-- Depois do fechamento ninguém altera: A (pago) recebe sugestoes_encerradas.
select testes.entrar_como(:'perfil_a');
select throws_ok(
  format('select public.salvar_sugestao(%L, %L)', :'bolao', '{1}'),
  'P0001', 'sugestoes_encerradas', 'bolão fechado recusa nova sugestão'
);

-- anon não chama as RPCs da F07.
select testes.entrar_anonimo();
select throws_ok(format('select public.ler_resumo_sugestoes(%L)', :'bolao'), '42501', null, 'anon não lê o resumo');
select throws_ok(format('select public.salvar_sugestao(%L, %L)', :'bolao', '{1}'), '42501', null, 'anon não salva sugestão');

select * from finish();
rollback;
