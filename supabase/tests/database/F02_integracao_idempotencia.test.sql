-- F02.9 (integração): comando_idempotente pelos papéis reais e por uma RPC definer de exemplo.
begin;
select plan(8);
\ir _apoio/F02_cenarios.psql
-- RPC de exemplo, como as das fases seguintes: definer, chama executar_idempotente com a sessão do cliente
create function public.f02_rpc_exemplo(p_chave text) returns jsonb
language plpgsql security definer set search_path = '' as $f$
begin
  if not public.executar_idempotente(p_chave, 'exemplo', '{"qtd":1}') then
    return interno.resultado_comando(p_chave, 'exemplo');
  end if;
  perform interno.gravar_resultado_comando(p_chave, 'exemplo', '{"feito":1}');
  return '{"feito":1,"primeira":true}';
end $f$;
grant execute on function public.f02_rpc_exemplo(text) to authenticated;
select testes.entrar_como(:'bruno');
select is(public.f02_rpc_exemplo('chave-exemplo-1'), '{"feito":1,"primeira":true}'::jsonb, 'primeira chamada executa');
select is(public.f02_rpc_exemplo('chave-exemplo-1'), '{"feito":1}'::jsonb, 'repetição devolve o resultado gravado');
select throws_ok($$ select id from public.comando_idempotente $$, '42501', null, 'cliente não lê a tabela');
select throws_ok($$ select public.executar_idempotente('chave-exemplo-1', 'exemplo') $$, '42501', null, 'cliente não chama executar_idempotente');
select throws_ok($$ select interno.resultado_comando('chave-exemplo-1', 'exemplo') $$, '42501', null, 'cliente não chama resultado_comando');
select testes.entrar_como(:'ana');
select is(public.f02_rpc_exemplo('chave-exemplo-1'), '{"feito":1,"primeira":true}'::jsonb, 'mesma chave de outra pessoa executa');
select testes.entrar_anonimo();
select throws_ok($$ select id from public.comando_idempotente $$, '42501', null, 'anon não lê a tabela');
select testes.sair();
select is((select count(*) from public.comando_idempotente where escopo = 'exemplo')::int, 2, 'uma linha por ator');
select * from finish();
rollback;
