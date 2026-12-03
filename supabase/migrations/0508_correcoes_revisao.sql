-- PGX-399: correções da segunda revisão do PR #10 (F05).
-- 1 e 4. aceitar_oferta_vaga exige os combinados vigentes (D-14.4), grava o aceite e leva o "dividida com".
-- 2. Desligar a aprovação libera os pedidos abertos (aprovados, com aviso), para não ficarem pendurados.
-- 3. minha_situacao_convite diz se a entrada está liberada, com a mesma regra de reservar_cotas.
-- 5. A pendência "Pedidos de entrada" só aparece para o organizador, o único que pode abrir a tela.

drop function public.aceitar_oferta_vaga(uuid, int, text);

create function public.aceitar_oferta_vaga(p_fila_id uuid, p_quantidade int, p_versao_combinados int,
  p_dividida_com text, p_chave_idempotencia text)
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
  v_vigente int;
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
  -- os combinados podem ter mudado desde a entrada na fila: a oferta só vale com a versão vigente
  if p_versao_combinados is null then
    perform interno.falhar('combinados_nao_aceitos');
  end if;
  select max(cv.versao) into v_vigente from public.combinado_versao cv where cv.bolao_id = v_bolao;
  if v_vigente is null or p_versao_combinados <> v_vigente then
    perform interno.falhar('combinados_desatualizados', coalesce(v_vigente::text, ''));
  end if;
  if p_quantidade is null or p_quantidade < 1 or p_quantidade > f.quantidade then
    perform interno.falhar('quantidade_invalida', f.quantidade::text);
  end if;
  -- as cotas seguradas pela própria oferta contam como disponíveis para quem a recebeu
  perform interno.exigir_quantidade(b, f.participante_id, p_quantidade, f.quantidade);

  perform interno.registrar_aceite(f.participante_id, v_bolao, p_versao_combinados, true, 'app', v_perfil);
  update public.fila_entrada x set estado = 'atendida' where x.id = f.id;
  v_res := interno.alocar_reserva(v_bolao, f.participante_id, p_quantidade, p_dividida_com);
  perform public.registrar_evento(v_bolao, 'oferta_aceita', v_perfil, pg_catalog.jsonb_build_object(
    'fila_id', f.id, 'quantidade', p_quantidade, 'reserva_id', v_res ->> 'reserva_id', 'numeros', v_res -> 'numeros',
    'expira_em', interno.instante_utc((v_res ->> 'expira_em')::timestamptz)));
  perform interno.ofertar_vaga(v_bolao);            -- a sobra do aceite parcial segue na fila
  perform interno.gravar_resultado_comando(v_chave, 'aceitar_oferta_vaga', v_res);
  return v_res;
end;
$$;

comment on function public.aceitar_oferta_vaga(uuid, int, int, text, text) is 'rpc:autenticado';
revoke execute on function public.aceitar_oferta_vaga(uuid, int, int, text, text) from public, anon, authenticated;
grant execute on function public.aceitar_oferta_vaga(uuid, int, int, text, text) to authenticated;

create or replace function public.configurar_aprovacao(p_bolao_id uuid, p_exige boolean)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  f public.fila_entrada;
  v_perfil uuid;
  v_liberados int := 0;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  b := public.travar_bolao(p_bolao_id);
  if b.estado not in ('rascunho', 'aberto') then
    perform interno.falhar('estado_invalido', b.estado);
  end if;
  if p_exige is null then
    perform interno.falhar('campo_invalido', 'exige_aprovacao');
  end if;
  if b.exige_aprovacao is distinct from p_exige then
    update public.bolao x set exige_aprovacao = p_exige where x.id = p_bolao_id;
    if not p_exige then
      -- sem aprovação, quem pediu entra como se tivesse sido aprovado (e fica sabendo)
      for f in select x.* from public.fila_entrada x
                where x.bolao_id = p_bolao_id and x.motivo = 'aprovacao' and x.estado = 'aguardando'
                order by x.entrou_em
      loop
        update public.fila_entrada x set estado = 'aprovada', decidido_em = pg_catalog.now()
         where x.id = f.id;
        update public.participante pa set status = 'ativo'
         where pa.id = f.participante_id and pa.status = 'pendente_aprovacao';
        select pa.perfil_id into v_perfil from public.participante pa where pa.id = f.participante_id;
        if v_perfil is not null then
          perform interno.enfileirar_aviso(v_perfil, 'entrada_decidida', p_bolao_id, 'fila:' || f.id::text || ':decidida',
            pg_catalog.jsonb_build_object('resultado', 'aprovada'));
        end if;
        v_liberados := v_liberados + 1;
      end loop;
    end if;
    perform public.registrar_evento(p_bolao_id, 'aprovacao_configurada', interno.perfil_atual(),
      pg_catalog.jsonb_build_object('exige', p_exige, 'pedidos_liberados', v_liberados));
  end if;
  return p_exige;
end;
$$;

create or replace function interno.minha_situacao_convite(p_bolao_id uuid, p_perfil_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_papel text;
  v_part public.participante;
  v_fila public.fila_entrada;
  v_posicao int;
  v_aceite int;
  v_vigente int;
begin
  if p_perfil_id is null then
    return null;
  end if;
  select bp.papel into v_papel from public.bolao_papel bp
   where bp.bolao_id = p_bolao_id and bp.perfil_id = p_perfil_id and bp.ativo
   order by case bp.papel when 'organizador' then 1 when 'coorganizador' then 2 else 3 end limit 1;
  select pa.* into v_part from public.participante pa where pa.bolao_id = p_bolao_id and pa.perfil_id = p_perfil_id;
  if v_papel is null and v_part.id is null then
    return null;
  end if;

  if v_part.id is not null then
    select f.* into v_fila from public.fila_entrada f
     where f.participante_id = v_part.id
     order by (f.estado in ('aguardando', 'ofertada', 'aprovada')) desc, f.entrou_em desc limit 1;
    if v_fila.id is not null and v_fila.estado = 'aguardando' and v_fila.motivo = 'lotacao' then
      select 1 + count(*)::int into v_posicao from public.fila_entrada f
       where f.bolao_id = p_bolao_id and f.estado = 'aguardando' and f.motivo = 'lotacao'
         and (f.entrou_em, f.id::text) < (v_fila.entrou_em, v_fila.id::text);
    end if;
    select max(cv.versao) into v_aceite from public.aceite_combinado a
      join public.combinado_versao cv on cv.id = a.versao_id where a.participante_id = v_part.id;
  end if;
  select max(cv.versao) into v_vigente from public.combinado_versao cv where cv.bolao_id = p_bolao_id;

  return pg_catalog.jsonb_build_object(
    'papel', coalesce(v_papel, 'participante'),
    'cotas', (select count(*)::int from public.cota c where c.titular_id = v_part.id and c.estado <> 'livre'),
    'reserva_ativa_id', (select r.id from public.reserva r where r.participante_id = v_part.id and r.estado = 'ativa'
                          order by r.criada_em desc limit 1),
    'fila', case when v_fila.id is null then null else pg_catalog.jsonb_build_object(
              'id', v_fila.id, 'motivo', v_fila.motivo, 'estado', v_fila.estado, 'posicao', v_posicao,
              'quantidade', v_fila.quantidade, 'oferta_ate', v_fila.oferta_ate) end,
    -- mesma regra de reservar_cotas: tem ou teve reserva, ou o pedido foi aprovado
    'entrada_liberada', interno.entrada_liberada(v_part.id),
    'aceite_versao', v_aceite,
    'reaceite_pendente', v_aceite is not null and v_vigente is not null and v_aceite < v_vigente);
end;
$$;

create or replace function interno.pendencias_painel(p_bolao_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with n as (
    select
      -- pedidos só para o organizador: o co-organizador não abre a tela de pedidos (D-13.22)
      (select count(*)::int from public.fila_entrada f
        where f.bolao_id = p_bolao_id and f.motivo = 'aprovacao' and f.estado = 'aguardando'
          and exists (select 1 from public.bolao_papel bp join public.perfil p on p.id = bp.perfil_id
                       where bp.bolao_id = p_bolao_id and bp.papel = 'organizador' and bp.ativo
                         and p.auth_id = auth.uid())) as pedidos,
      (select count(*)::int from public.fila_entrada f
        where f.bolao_id = p_bolao_id and f.motivo = 'lotacao' and f.estado in ('aguardando', 'ofertada')) as fila)
  select coalesce(pg_catalog.jsonb_agg(x.item order by x.ordem), '[]'::jsonb)
    from (
      select 1 as ordem, pg_catalog.jsonb_build_object('tipo', 'pedidos_entrada', 'quantidade', n.pedidos,
               'rota', '/bolao/' || p_bolao_id::text || '/pedidos', 'titulo', 'Pedidos de entrada',
               'detalhe', n.pedidos::text || case when n.pedidos = 1 then ' pessoa esperando sua aprovação'
                                                  else ' pessoas esperando sua aprovação' end) as item
        from n where n.pedidos > 0
      union all
      select 2, pg_catalog.jsonb_build_object('tipo', 'fila', 'quantidade', n.fila,
               'rota', '/bolao/' || p_bolao_id::text, 'titulo', 'Lista de espera',
               'detalhe', n.fila::text || case when n.fila = 1 then ' pessoa na fila' else ' pessoas na fila' end)
        from n where n.fila > 0) x;
$$;
