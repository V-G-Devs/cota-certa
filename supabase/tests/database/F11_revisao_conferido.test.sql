-- F11 (revisão), defeito: G02 não pode dizer "Não foi dessa vez" antes de a versão mostrada ser conferida.
begin;
\ir _apoio/F11_cenarios.psql
select plan(2);
select testes.cenario_bolao('registrado', testes.jogos_casos_8_3(), '{1,2,3,5}') as id \gset g_
select testes.perfil('bia') as id \gset bia_
select testes.entrar_servico();
select (interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,10,17,29,44,55}', '{}')).id as id \gset r_
select testes.entrar_como(:'bia_id');
select is((public.ler_resultado_bolao(:'g_id') ->> 'conferido')::boolean, false,
  'ler_resultado_bolao: versão mostrada ainda não conferida neste bolão');

select testes.entrar_servico();
select interno.aplicar_resultado(:'g_id', :'r_id', testes.conferencia_esperada_8_3(:'g_id'));
select testes.entrar_como(:'bia_id');
select is((public.ler_resultado_bolao(:'g_id') ->> 'conferido')::boolean, true,
  'ler_resultado_bolao: provisório conferido neste bolão');

select * from finish();
rollback;
