-- F10 (revisão): carimbo de tempo gravado é imutável. A trava de interno.carimbos_pendentes acaba
-- com a chamada (a Edge não abre transação), então dois lotes do pg_cron podem pegar o mesmo item:
-- a segunda gravação e uma falha tardia viram no-op em vez de trocar o token ou voltar a 'erro'.

create or replace function interno.gravar_carimbo(
  p_id uuid,
  p_emissor text,
  p_token bytea,
  p_carimbado_em timestamptz
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_bolao_id uuid;
  v_seq bigint;
  v_estado text;
begin
  if p_token is null or pg_catalog.octet_length(p_token) = 0 then
    perform interno.falhar('campo_invalido', 'token');
  end if;

  select c.estado into v_estado from public.carimbo_tempo c where c.id = p_id for update;
  if not found then
    perform interno.falhar('carimbo_inexistente');
  end if;
  if v_estado = 'carimbado' then
    return;
  end if;

  update public.carimbo_tempo c
     set estado = 'carimbado',
         emissor = coalesce(nullif(pg_catalog.btrim(p_emissor), ''), 'tsa'),
         token = p_token,
         carimbado_em = coalesce(p_carimbado_em, interno.agora()),
         ultimo_erro = null
   where c.id = p_id
  returning c.bolao_id, c.seq into v_bolao_id, v_seq;

  -- O carimbo da ponta cobre toda a cadeia anterior: vincula bilhetes ainda sem carimbo até v_seq.
  update public.bilhete b
     set carimbo_id = p_id
   where b.bolao_id = v_bolao_id
     and b.evento_seq <= v_seq
     and b.carimbo_id is null;
end;
$$;

create or replace function interno.falhar_carimbo(p_id uuid, p_erro text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_agora timestamptz := interno.agora();
begin
  if not exists (select 1 from public.carimbo_tempo c where c.id = p_id) then
    perform interno.falhar('carimbo_inexistente');
  end if;

  update public.carimbo_tempo c
     set estado = 'erro',
         tentativas = c.tentativas + 1,
         ultimo_erro = pg_catalog.left(coalesce(p_erro, 'erro_tsa'), 500),
         proxima_tentativa_em = v_agora + pg_catalog.make_interval(
           mins => least((pg_catalog.power(2, least(c.tentativas + 1, 10)))::int, 60)
         )
   where c.id = p_id
     and c.estado <> 'carimbado';
end;
$$;
