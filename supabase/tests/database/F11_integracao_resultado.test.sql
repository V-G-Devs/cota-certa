-- F11 (integração/fumaça): fluxo completo da noite do sorteio (31/12/2026) no concurso 0:
-- API propõe provisório -> conferência provisória -> leitura como participante ->
-- duas pessoas da equipe confirmam -> conferência oficial -> bolão sorteado ->
-- cadeia de auditoria íntegra e zero avisos duplicados.
begin;
\ir _apoio/F11_cenarios.psql
select plan(8);

-- Confirma seed da Virada 2026 (31/12/2026 20:00 -03, nunca 01/01)
select is(
  (select to_char(sorteio_previsto_em at time zone 'America/Sao_Paulo', 'YYYY-MM-DD HH24:MI')
     from public.concurso where modalidade = 'megasena' and numero = 0),
  '2026-12-31 20:00',
  'concurso da Virada 2026 previsto para 31/12/2026 20:00'
);

select testes.cenario_bolao('registrado', testes.jogos_casos_8_3(), '{1,2,3,5}') as id \gset b_
select testes.perfil('bia') as id \gset bia_

-- 1) API propõe provisório e confere
select testes.entrar_servico();
select (interno.propor_resultado(testes.concurso(0), 'api_caixa', '{4,10,17,29,44,55}', '{"quina":{"ganhadores":10,"valor_ct":5123456,"base":"bruto"}}')).id as id \gset rp_
select interno.aplicar_resultado(:'b_id', :'rp_id', testes.conferencia_esperada_8_3(:'b_id'));

select testes.entrar_como(:'bia_id');
select is(
  public.ler_resultado_bolao(:'b_id') -> 'resultado' ->> 'estado',
  'provisorio',
  'participante vê resultado provisório antes da dupla confirmação'
);

-- 2) Duas pessoas da equipe confirmam no X09 (via Edge service_role)
select testes.entrar_servico();
select (interno.propor_resultado(testes.concurso(0), 'manual', '{4,10,17,29,44,55}', '{"quina":{"ganhadores":10,"valor_ct":5123456,"base":"bruto"}}', null, testes.operador('ana'))).id as id \gset ro_
select is(
  (interno.confirmar_resultado(:'ro_id', testes.operador('bia'), '{4,10,17,29,44,55}', '{"quina":{"ganhadores":10,"valor_ct":5123456,"base":"bruto"}}')).estado,
  'oficial',
  'dupla confirmação promove resultado a oficial'
);

-- 3) Conferência oficial e leitura pelo participante
select is(
  interno.aplicar_resultado(:'b_id', :'ro_id', testes.conferencia_esperada_8_3(:'b_id')) ->> 'estado_bolao',
  'sorteado',
  'bolão transiciona para sorteado no oficial'
);

select testes.entrar_como(:'bia_id');
select is(
  public.ler_resultado_bolao(:'b_id') -> 'resultado' ->> 'estado',
  'oficial',
  'participante vê resultado oficial'
);
select is(
  (public.ler_resultado_bolao(:'b_id') ->> 'premiado')::boolean,
  true,
  'bolão aparece como premiado'
);

select testes.sair();
select is(
  interno.primeira_quebra_cadeia(:'b_id'),
  null::bigint,
  'cadeia de auditoria do bolão segue íntegra após provisório e oficial'
);
select is(
  (select count(*) from public.notificacao where bolao_id = :'b_id' and tipo = 'resultado_conferido'),
  (select count(*) from testes.membros(:'b_id')),
  'cada membro recebe exatamente um aviso resultado_conferido'
);

select * from finish();
rollback;
