-- F05.5: lista de espera. Fila por ordem de chegada; oferta de consumo único com prazo de 6 h
-- (configuração oferta_fila); aceite parcial; a sobra segue para o próximo (L-26, D-14.7).
-- Avisos só pela F14.1 (enfileirar_aviso*); eventos sem dado pessoal.

-- Posição na fila de lotação (1 = próxima), a mesma regra de minha_situacao_convite.
create function interno.posicao_fila(p_fila_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select 1 + count(*)::int
    from public.fila_entrada f, public.fila_entrada me
   where me.id = p_fila_id and f.bolao_id = me.bolao_id and f.estado = 'aguardando' and f.motivo = 'lotacao'
     and (f.entrou_em, f.id::text) < (me.entrou_em, me.id::text);
$$;

-- Oferta as cotas disponíveis à fila, na ordem de chegada. Chamada com ou sem a trava (trava aqui).
create function interno.ofertar_vaga(p_bolao_id uuid)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_disp int;
  v_folga int;
  v_qtd int;
  v_total int := 0;
  v_prazo interval;
  f record;
begin
  b := public.travar_bolao(p_bolao_id);
  -- ofertas vencidas: consumo único, a vez passa
  for f in
    update public.fila_entrada x set estado = 'expirada'
     where x.bolao_id = p_bolao_id and x.estado = 'ofertada' and x.oferta_ate <= pg_catalog.now()
    returning x.id
  loop
    perform public.registrar_evento(p_bolao_id, 'oferta_expirada', null, pg_catalog.jsonb_build_object('fila_id', f.id));
  end loop;
  if b.estado <> 'aberto' or pg_catalog.now() >= b.fecha_em then
    return 0;
  end if;
  v_disp := interno.cotas_disponiveis(p_bolao_id);
  v_prazo := (interno.regras_bolao(p_bolao_id) ->> 'oferta_fila')::interval;
  for f in
    select x.id, x.participante_id, x.quantidade, x.ofertas, pa.perfil_id
      from public.fila_entrada x join public.participante pa on pa.id = x.participante_id
     where x.bolao_id = p_bolao_id and x.estado = 'aguardando' and x.motivo = 'lotacao'
     order by x.entrou_em, x.id::text
  loop
    exit when v_disp < 1;
    v_folga := b.max_por_pessoa - interno.cotas_do_participante(f.participante_id);
    continue when v_folga < 1;                      -- já no máximo: pula (Review Focus 3)
    v_qtd := least(f.quantidade, v_disp, v_folga);
    update public.fila_entrada x
       set estado = 'ofertada', quantidade = v_qtd, oferta_ate = pg_catalog.now() + v_prazo, ofertas = x.ofertas + 1
     where x.id = f.id;
    perform public.registrar_evento(p_bolao_id, 'vaga_ofertada', null, pg_catalog.jsonb_build_object(
      'fila_id', f.id, 'quantidade', v_qtd, 'oferta_ate', interno.instante_utc(pg_catalog.now() + v_prazo)));
    perform interno.enfileirar_aviso(f.perfil_id, 'vaga_lista_espera', p_bolao_id,
      'fila:' || f.id::text || ':oferta:' || (f.ofertas + 1)::text);
    v_disp := v_disp - v_qtd;
    v_total := v_total + v_qtd;
  end loop;
  return v_total;
end;
$$;

-- Job: bolões abertos com fila esperando e cotas disponíveis, ou com oferta vencida.
create function interno.processar_fila()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_bolao uuid;
  v_n int := 0;
begin
  for v_bolao in
    select distinct f.bolao_id from public.fila_entrada f join public.bolao b on b.id = f.bolao_id
     where b.estado = 'aberto'
       and ((f.estado = 'ofertada' and f.oferta_ate <= pg_catalog.now())
            or (f.estado = 'aguardando' and f.motivo = 'lotacao' and interno.cotas_disponiveis(f.bolao_id) > 0))
     order by f.bolao_id
  loop
    v_n := v_n + interno.ofertar_vaga(v_bolao);
  end loop;
  return v_n;
end;
$$;

select cron.schedule('processar_fila', '* * * * *', 'select interno.processar_fila()');

-- ---------------------------------------------------------------------------------------------
-- RPCs.

create function public.entrar_fila(p_codigo text, p_quantidade int, p_nome text, p_declarou_18 boolean,
  p_versao_combinados int)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_bolao uuid;
  b public.bolao;
  v_part uuid;
  v_status text;
  v_ativa public.fila_entrada;
  v_motivo text;
  v_fila uuid;
  v_nome_curto text;
begin
  v_bolao := interno.bolao_do_convite(p_codigo);
  b := public.travar_bolao(v_bolao);
  perform interno.exigir_reserva_aberta(b);
  perform interno.exigir_conta_apta(v_perfil);
  perform interno.exigir_sem_suspensao(v_perfil, v_bolao);
  perform interno.validar_entrada(v_bolao, p_nome, p_declarou_18, p_versao_combinados);

  select pa.id, pa.status into v_part, v_status from public.participante pa
   where pa.bolao_id = v_bolao and pa.perfil_id = v_perfil;
  if v_status = 'recusado' then
    perform interno.falhar('pedido_recusado');
  end if;
  select f.* into v_ativa from public.fila_entrada f
   where f.participante_id = v_part and f.estado in ('aguardando', 'ofertada');
  if found then
    perform interno.falhar('ja_na_fila', coalesce(interno.posicao_fila(v_ativa.id)::text, ''));
  end if;

  if b.exige_aprovacao and not interno.entrada_liberada(v_part)
     and coalesce(interno.cotas_do_participante(v_part), 0) = 0 then
    if exists (select 1 from public.fila_entrada f where f.participante_id = v_part
                and f.motivo = 'aprovacao' and f.estado = 'recusada') then
      perform interno.falhar('pedido_recusado');
    end if;
    v_motivo := 'aprovacao';
  else
    if interno.cotas_disponiveis(v_bolao) >= 1 then
      perform interno.falhar('ha_vagas');
    end if;
    v_motivo := 'lotacao';
  end if;
  if p_quantidade is null or p_quantidade < 1 then
    perform interno.falhar('quantidade_invalida');
  end if;
  if coalesce(interno.cotas_do_participante(v_part), 0) + p_quantidade > b.max_por_pessoa then
    perform interno.falhar('limite_por_pessoa',
      greatest(b.max_por_pessoa - coalesce(interno.cotas_do_participante(v_part), 0), 0)::text);
  end if;

  v_part := interno.garantir_participante(v_bolao, v_perfil, p_nome, 'app');
  if interno.cotas_do_participante(v_part) = 0 then
    update public.participante pa
       set status = case v_motivo when 'aprovacao' then 'pendente_aprovacao' else 'na_fila' end
     where pa.id = v_part;
  end if;
  perform interno.registrar_aceite(v_part, v_bolao, p_versao_combinados, true, 'app', v_perfil);

  -- clock_timestamp: duas entradas na mesma transação ainda têm ordem
  insert into public.fila_entrada (bolao_id, participante_id, motivo, quantidade, entrou_em)
  values (v_bolao, v_part, v_motivo, p_quantidade, pg_catalog.clock_timestamp())
  returning id into v_fila;
  perform public.registrar_evento(v_bolao,
    case v_motivo when 'aprovacao' then 'entrada_solicitada' else 'fila_entrada' end, v_perfil,
    pg_catalog.jsonb_build_object('fila_id', v_fila, 'quantidade', p_quantidade));
  if v_motivo = 'aprovacao' then
    select pa.nome_curto into v_nome_curto from public.participante pa where pa.id = v_part;
    perform interno.enfileirar_aviso_membros(v_bolao, 'pedido_aprovacao', 'fila:' || v_fila::text || ':pedido',
      pg_catalog.jsonb_build_object('nome', v_nome_curto), array['organizador']);
  end if;
  return pg_catalog.jsonb_build_object('fila_id', v_fila, 'motivo', v_motivo,
    'posicao', case v_motivo when 'lotacao' then interno.posicao_fila(v_fila) end);
end;
$$;

comment on function public.entrar_fila(text, int, text, boolean, int) is 'rpc:autenticado';

create function public.aceitar_oferta_vaga(p_fila_id uuid, p_quantidade int, p_chave_idempotencia text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_bolao uuid;
  b public.bolao;
  f public.fila_entrada;
  v_res jsonb;
  v_chave text;
begin
  if p_chave_idempotencia is null or pg_catalog.char_length(p_chave_idempotencia) not between 1 and 120 then
    perform interno.falhar('chave_invalida');
  end if;
  v_chave := 'aceitar_oferta_vaga:' || p_chave_idempotencia;
  -- só o dono vê a própria oferta; de outra pessoa é como se não existisse
  select x.bolao_id into v_bolao from public.fila_entrada x join public.participante pa on pa.id = x.participante_id
   where x.id = p_fila_id and pa.perfil_id = v_perfil;
  if v_bolao is null then
    perform interno.falhar('oferta_inexistente');
  end if;
  b := public.travar_bolao(v_bolao);
  if not public.executar_idempotente(v_chave, 'aceitar_oferta_vaga', pg_catalog.jsonb_build_object(
       'fila_id', p_fila_id::text, 'quantidade', p_quantidade)) then
    return interno.resultado_comando(v_chave, 'aceitar_oferta_vaga');
  end if;
  select x.* into f from public.fila_entrada x where x.id = p_fila_id;
  if f.estado = 'expirada' or (f.estado = 'ofertada' and f.oferta_ate <= pg_catalog.now()) then
    perform interno.falhar('oferta_expirada');
  end if;
  if f.estado <> 'ofertada' then
    perform interno.falhar('oferta_inexistente');
  end if;
  perform interno.exigir_reserva_aberta(b);
  perform interno.exigir_conta_apta(v_perfil);
  perform interno.exigir_sem_suspensao(v_perfil, v_bolao);
  if p_quantidade is null or p_quantidade < 1 or p_quantidade > f.quantidade then
    perform interno.falhar('quantidade_invalida', f.quantidade::text);
  end if;
  -- as cotas seguradas pela própria oferta contam como disponíveis para quem a recebeu
  perform interno.exigir_quantidade(b, f.participante_id, p_quantidade, f.quantidade);

  update public.fila_entrada x set estado = 'atendida' where x.id = f.id;
  v_res := interno.alocar_reserva(v_bolao, f.participante_id, p_quantidade, null);
  perform public.registrar_evento(v_bolao, 'oferta_aceita', v_perfil, pg_catalog.jsonb_build_object(
    'fila_id', f.id, 'quantidade', p_quantidade, 'reserva_id', v_res ->> 'reserva_id', 'numeros', v_res -> 'numeros',
    'expira_em', interno.instante_utc((v_res ->> 'expira_em')::timestamptz)));
  perform interno.ofertar_vaga(v_bolao);            -- a sobra do aceite parcial segue na fila
  perform interno.gravar_resultado_comando(v_chave, 'aceitar_oferta_vaga', v_res);
  return v_res;
end;
$$;

comment on function public.aceitar_oferta_vaga(uuid, int, text) is 'rpc:autenticado';

create function public.sair_da_fila(p_fila_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_bolao uuid;
  f public.fila_entrada;
begin
  select x.bolao_id into v_bolao from public.fila_entrada x join public.participante pa on pa.id = x.participante_id
   where x.id = p_fila_id and pa.perfil_id = v_perfil;
  if v_bolao is null then
    perform interno.falhar('sem_permissao');
  end if;
  perform public.travar_bolao(v_bolao);
  select x.* into f from public.fila_entrada x where x.id = p_fila_id;
  if f.estado not in ('aguardando', 'ofertada') then
    return;                                          -- já saiu, foi atendida ou venceu
  end if;
  update public.fila_entrada x set estado = 'cancelada' where x.id = f.id;
  update public.participante pa set status = 'saiu'
   where pa.id = f.participante_id and pa.status in ('na_fila', 'pendente_aprovacao')
     and interno.cotas_do_participante(pa.id) = 0;
  perform public.registrar_evento(v_bolao, 'fila_saida', v_perfil, pg_catalog.jsonb_build_object('fila_id', f.id));
  if f.estado = 'ofertada' then
    perform interno.ofertar_vaga(v_bolao);          -- a vaga oferecida passa adiante
  end if;
end;
$$;

comment on function public.sair_da_fila(uuid) is 'rpc:autenticado';

revoke execute on function interno.posicao_fila(uuid), interno.ofertar_vaga(uuid), interno.processar_fila()
  from public, anon, authenticated;
grant execute on function interno.ofertar_vaga(uuid), interno.processar_fila() to service_role;
revoke execute on function public.entrar_fila(text, int, text, boolean, int), public.aceitar_oferta_vaga(uuid, int, text),
  public.sair_da_fila(uuid) from public, anon, authenticated;
grant execute on function public.entrar_fila(text, int, text, boolean, int), public.aceitar_oferta_vaga(uuid, int, text),
  public.sair_da_fila(uuid) to authenticated;
