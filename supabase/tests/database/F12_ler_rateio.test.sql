begin;
\ir _apoio/F12_cenarios.psql
select plan(11);

select testes.bolao_rateavel(36) as bolao \gset
select organizador_id as org from public.bolao where id = :'bolao' \gset
select testes.perfil('bia') as bia, testes.perfil('Visitante F12') as visitante \gset
select testes.entrar_como(:'visitante');
select throws_ok(format('select public.ler_rateio(%L)', :'bolao'), 'P0001', 'sem_permissao', 'visitante não vê o rateio');
select testes.sair();

select testes.estimar_rateio(:'bolao', 84000);
select testes.entrar_como(:'bia');
select is(public.ler_rateio(:'bolao')->>'estagio', 'oficial', 'estimativa baseada em faixas oficiais');
select is((public.ler_rateio(:'bolao')->>'ir_ct')::bigint, 36000::bigint, 'IR estimado');
select is(public.ler_rateio(:'bolao')->>'resgate_ate', '2027-03-31', '90 dias no calendário do concurso');
select testes.sair();

select testes.rateio_final(:'bolao', 83999) as rateio \gset
select testes.entrar_como(:'org');
select public.confirmar_rateio(:'bolao', :'rateio', 'confirmar-leitura');
select testes.sair();
update public.rateio set confirmado_em = now() - interval '6 days' where id = :'rateio';
select testes.entrar_como(:'bia');
select is(public.ler_rateio(:'bolao')->>'estagio', 'recebido', 'líquido confirmado');
select is((public.ler_rateio(:'bolao')#>>'{meu_premio,valor_ct}')::bigint, 2334::bigint, 'parcela da própria cota');
select is(public.ler_rateio(:'bolao')#>>'{meu_premio,atrasado}', 'true', 'repasse atrasado após 6 dias');
select is(public.ler_rateio(:'bolao')->>'justificativa', 'Valor recebido', 'justificativa visível ao grupo');
select ok(public.ler_rateio(:'bolao')::text !~ '\+55|"telefone"|"chave"', 'nenhum telefone ou chave completa');
select testes.sair();

select testes.cenario_bolao('montado_nao_declarado', testes.jogos_virada(), '{}') as bloqueado \gset
select testes.entrar_como(:'bia');
select is(public.ler_rateio(:'bloqueado')->>'bloqueio', 'registro_nao_declarado', 'bloqueio em bolão não declarado');
select is(public.ler_rateio(:'bloqueado')->'por_participante', '[]'::jsonb, 'bloqueio deixa a divisão vazia');
select testes.sair();
select * from finish();
rollback;

