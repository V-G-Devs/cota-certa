-- F17.10 (PGX-379): preparo do ensaio geral (30/12 a 01/01 comprimido). SOMENTE no projeto de
-- ensaio (cota-certa-ensaio) ou no Supabase local descartável. Nunca na produção.
--
-- Roda como dono do banco, com a mesma guarda de carga/preparar_carga.sql (carga/_guarda_ensaio.sql):
--   -v confirmo_ensaio=sim  -v ref_ensaio=<ref de 20 caracteres do ensaio> (ou local)
--   -v dia=AAAA-MM-DD       dia do ensaio que faz o papel de 30/12 (o seguinte faz o de 31/12)
--   -v saida=<arquivo>      fora do repositório: SQL para os operadores da equipe
--
-- O que faz:
--   1. Concurso fictício 9999 "Ensaio Geral (ficticio)": encerra apostas em D+1 17:00 e sorteio
--      em D+1 20:00 (America/Sao_Paulo). Rodar de novo só ajusta as datas (enquanto aberto).
--   2. Grava em :saida a proposta de configuração (política de prazos): conciliação de 30 min,
--      selo 60 min depois do fechamento e os instantes de 30/12-31/12 deslocados para D e D+1.
--      A configuração só muda pela F15: o operador A roda o arquivo (propor_configuracao) e o
--      operador B, com OUTRO login, publica (prazos são sensíveis: revisao_exige_outro_operador).
--
-- Uso típico (ensaio):
--   psql service=cota-certa-ensaio -v confirmo_ensaio=sim -v ref_ensaio=<ref> -v dia=2026-12-17 \
--     -v saida=$HOME/ensaio/operadores.sql -f carga/preparar_ensaio.sql
--   psql service=cota-certa-ensaio-eq-a -f $HOME/ensaio/operadores.sql
--   psql service=cota-certa-ensaio-eq-b -c "select public.publicar_configuracao('<id>', 'Conferido: ensaio geral')"
\set ON_ERROR_STOP on
\set QUIET on

\if :{?confirmo_ensaio}
\else
  \set confirmo_ensaio nao
\endif
\if :{?ref_ensaio}
\else
  \set ref_ensaio ''
\endif
\if :{?dia}
\else
  \set dia ''
\endif
\if :{?saida}
\else
  do $saida$ begin raise exception 'carga_parametro: informe -v saida=<arquivo fora do repositorio>'; end $saida$;
\endif

select set_config('carga.confirmo', :'confirmo_ensaio', false) as _c,
       set_config('carga.ref', :'ref_ensaio', false) as _r,
       set_config('carga.dia', :'dia', false) as _d \gset

\ir _guarda_ensaio.sql

do $parametros$
declare
  v_dia date;
begin
  begin
    v_dia := current_setting('carga.dia')::date;
  exception when others then
    raise exception 'carga_parametro: dia precisa ser AAAA-MM-DD (recebido "%")', current_setting('carga.dia');
  end;
  if v_dia < (now() at time zone 'America/Sao_Paulo')::date then
    raise exception 'carga_parametro: dia no passado (%)', v_dia;
  end if;
end
$parametros$;

-- 1. Concurso fictício 9999.
with cfg as (
  select c.id from public.config_loteria c
   where c.modalidade = 'megasena' and c.estado = 'publicada' order by c.versao desc limit 1
), datas as (
  select ((current_setting('carga.dia')::date + 1) + time '17:00') at time zone 'America/Sao_Paulo' as encerra,
         ((current_setting('carga.dia')::date + 1) + time '20:00') at time zone 'America/Sao_Paulo' as sorteio
)
insert into public.concurso (config_id, modalidade, numero, nome, fuso, encerra_apostas_em,
  sorteio_previsto_em, origem_calendario)
select cfg.id, 'megasena', 9999, 'Ensaio Geral (ficticio)', 'America/Sao_Paulo', d.encerra, d.sorteio,
       'ENSAIO GERAL F17.10; NAO OFICIAL'
  from cfg, datas d
on conflict (modalidade, numero) do update
   set encerra_apostas_em = excluded.encerra_apostas_em,
       sorteio_previsto_em = excluded.sorteio_previsto_em
 where public.concurso.status = 'aberto' and public.concurso.origem_calendario like 'ENSAIO GERAL%';

do $confere$
begin
  if not exists (select 1 from public.concurso c where c.modalidade = 'megasena' and c.numero = 9999
                    and c.origem_calendario like 'ENSAIO GERAL%') then
    raise exception 'carga_guarda: concurso 9999 existe e nao e o do ensaio';
  end if;
end
$confere$;

-- 2. Proposta de configuração para os operadores (deslocamento de dias a partir de 30/12/2026).
select c.versao as versao_base,
       pg_catalog.jsonb_build_object('politicas_prazo',
         pg_catalog.jsonb_build_object('conciliacao_duracao', '00:30:00', 'selo_apos_fechamento', '01:00:00')
         || (select pg_catalog.jsonb_object_agg(k, interno.instante_utc(
                    (c.politicas_prazo ->> k)::timestamptz
                    + (current_setting('carga.dia')::date - date '2026-12-30') * interval '1 day'))
               from unnest(array['fechamento_padrao', 'fechamento_maximo', 'abertura_lotericas',
                                 'aviso_registro_desde', 'alerta_equipe_registro', 'limite_registro']) k
              where c.politicas_prazo ? k))::text as alteracoes
  from public.config_loteria c
 where c.modalidade = 'megasena' and c.estado = 'publicada'
 order by c.versao desc limit 1 \gset

\pset tuples_only on
\pset format unaligned
\o :saida
\qecho '-- Gerado por carga/preparar_ensaio.sql (F17.10). SOMENTE no cota-certa-ensaio.'
\qecho '-- Operador A (papel configuracao) roda este arquivo; o operador B, com OUTRO login, publica.'
\qecho '\\set ON_ERROR_STOP on'
-- Guarda do próprio arquivo: com ref de ensaio, só roda numa conexão cujo host ou usuário contém o
-- ref (direta db.<ref>.supabase.co; pooler <login>.<ref>). Operadores não leem o Vault.
select current_setting('carga.ref') ~ '^[a-z0-9]{20}$' as ref_remoto \gset
\if :ref_remoto
select format($q$select (:'HOST' || ' ' || :'USER') like %L as conexao_do_ensaio \gset$q$,
              '%' || current_setting('carga.ref') || '%');
\qecho '\\if :conexao_do_ensaio'
\qecho '\\else'
select format($q$do $g$ begin raise exception 'arquivo do ensaio %s rodando fora dele (host/usuario sem o ref)'; end $g$;$q$,
              current_setting('carga.ref'));
\qecho '\\endif'
\endif
select format($q$select public.propor_configuracao('megasena', %s, %L::jsonb, now(), %L) as proposta \gset$q$,
              :versao_base, :'alteracoes',
              'ENSAIO GERAL F17.10: prazos comprimidos e agenda em ' || current_setting('carga.dia')
              || '; somente cota-certa-ensaio');
select $q$select format('Operador B: select public.publicar_configuracao(%L, %L);', :'proposta', 'Conferido: ensaio geral') as instrucao \gset$q$;
\qecho '\\echo :instrucao'
\o
\pset tuples_only off
\pset format aligned

select format('ENSAIO PREPARADO concurso 9999, dia %s, configuracao base v%s; operadores: %s',
              current_setting('carga.dia'), :versao_base, :'saida') as resumo \gset
\echo :resumo
