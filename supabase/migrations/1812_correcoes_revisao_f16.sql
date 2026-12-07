-- PGX-402: correções da revisão da F16 (achados S9, S10, S11, S13 e parte do S8).
-- S9: o backoff calculava power(2, tentativas)::int antes do teto; na 31ª falha estourava int e a
--     entrada travava as rodadas do cron. O expoente agora é limitado antes da potência.
-- S8 (parte): uma entrada já processada ou ignorada não volta a 'erro' quando um segundo worker
--     termina depois do primeiro.
-- S10: o gatilho do automático tratava qualquer saída de 'rascunho' como publicação e abortava a
--     expiração de rascunhos (rascunho → cancelado). Agora só rascunho → aberto exige conexão, e a
--     publicação revalida o convite do beta.
-- S11: estado_pagamento_reserva diz se as cotas entraram no jogo e se há devolução pendente; a D02
--     não mostra mais um Pix fora do prazo como cota confirmada.
-- S13: reserva inexistente e reserva alheia respondem o mesmo código.

create or replace function interno.marcar_entrada_webhook(p_id uuid, p_estado text, p_erro text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_estado is null or p_estado not in ('processando', 'processada', 'erro', 'ignorada') then
    perform interno.falhar('estado_invalido', coalesce(p_estado, 'null'));
  end if;
  update public.entrada_webhook e
     set estado = p_estado,
         tentativas = e.tentativas + case when p_estado = 'erro' then 1 else 0 end,
         proxima_tentativa_em = case when p_estado = 'erro'
           then pg_catalog.now() + pg_catalog.make_interval(mins => least(power(2, least(e.tentativas, 6))::int, 60))
           else null end,
         erro = case when p_estado = 'erro' then pg_catalog.left(p_erro, 200) else null end,
         processada_em = case when p_estado in ('processada', 'ignorada') then pg_catalog.now() else e.processada_em end
   where e.id = p_id and e.estado not in ('quarentena', 'processada', 'ignorada');
end;
$$;

create or replace function interno.bolao_modo_automatico()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare v_conexao uuid;
begin
  if new.modo_pix is distinct from 'automatico' then
    return null;
  end if;
  if (tg_op = 'INSERT' or old.modo_pix is distinct from 'automatico')
     and not public.no_beta_abacatepay(new.organizador_id) then
    perform interno.falhar('modo_pix_indisponivel');
  end if;
  -- Só a publicação (rascunho → aberto). Cancelar um rascunho vencido não depende de conexão.
  if tg_op = 'UPDATE' and old.estado = 'rascunho' and new.estado = 'aberto' then
    if not public.no_beta_abacatepay(new.organizador_id) then
      perform interno.falhar('modo_pix_indisponivel');
    end if;
    select c.id into v_conexao from public.conexao_abacatepay c
     where c.organizador_id = new.organizador_id and c.status = 'ativa'
     order by (c.ambiente = 'producao') desc, c.ativada_em desc
     limit 1;
    if v_conexao is null then
      perform interno.falhar('conexao_inativa');
    end if;
    update public.chave_pix_historico k set conexao_id = v_conexao
     where k.bolao_id = new.id and k.versao = 1;
  end if;
  return null;
end;
$$;

create or replace function public.estado_pagamento_reserva(p_reserva_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_reserva public.reserva;
  v_titular uuid;
  v_pag public.pagamento;
begin
  select r.* into v_reserva from public.reserva r where r.id = p_reserva_id;
  select pa.perfil_id into v_titular from public.participante pa where pa.id = v_reserva.participante_id;
  if v_reserva.id is null or (v_titular is distinct from v_perfil
     and not interno.tem_papel(v_reserva.bolao_id, array['organizador', 'coorganizador'])) then
    perform interno.falhar('reserva_inexistente');
  end if;
  select p.* into v_pag from public.pagamento p
   where p.reserva_id = p_reserva_id
   order by (p.estado = 'confirmado') desc, p.criado_em desc
   limit 1;
  return pg_catalog.jsonb_build_object(
    'pagamento_id', v_pag.id,
    'estado', v_pag.estado,
    'meio', v_pag.meio,
    'confirmado_em', v_pag.confirmado_em,
    'alocado', exists (select 1 from public.pagamento_cota pc where pc.pagamento_id = v_pag.id and pc.ativo),
    'devolucao_pendente', exists (select 1 from public.ajuste_cota a
                                   where a.pagamento_id = v_pag.id and a.estado = 'pendente'));
end;
$$;
