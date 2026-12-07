-- F17.11 (PGX-380): portão de lançamento. Somente leitura. Falha antes de liberar se:
--   - o Passe estiver ligado (D-08: desligado no lançamento);
--   - o AbacatePay beta estiver ligado sem -v aceite_abacatepay=sim (aceite escrito registrado
--     em docs/lancamento/checklist-confirmacoes.md; D-07, L-04, L-54);
--   - qualquer conferência de scripts/lancamento/fumaca.sql falhar.
-- Uso: psql service=cota-certa -v ON_ERROR_STOP=1 [-v aceite_abacatepay=sim] -f scripts/lancamento/portao.sql
\set ON_ERROR_STOP on
\if :{?aceite_abacatepay}
\else
  \set aceite_abacatepay nao
\endif
select set_config('cota.aceite_abacatepay', :'aceite_abacatepay', false) as _aceite \gset

do $portao$
begin
  if interno.recurso_ligado(null, 'passe_ligado') then
    raise exception 'portao: passe_ligado ligado (D-08: o Passe fica desligado no lancamento)';
  end if;
  if interno.recurso_ligado(null, 'abacatepay_beta')
     and current_setting('cota.aceite_abacatepay') is distinct from 'sim' then
    raise exception 'abacatepay_beta ligado sem aceite registrado';
  end if;
end
$portao$;

-- O portão confere sempre as duas partes da fumaça, mesmo com -v contexto=restauracao (PGX-400).
\set contexto lancamento
\ir fumaca.sql
\echo PORTAO ABERTO
