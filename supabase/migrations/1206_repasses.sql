create function interno.encerrar_bolao(p_bolao_id uuid)
returns boolean
language sql security definer
set search_path = ''
as $$ select false; $$;

-- A política usa apenas a sessão e a associação vigente do comprovante, sem expor o repasse.
create function public.comprovante_repasse_visivel(p_arquivo_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.premio_participante pp
    join public.participante p on p.id = pp.participante_id
    join public.perfil per on per.id = p.perfil_id
    where pp.comprovante_id = p_arquivo_id and per.auth_id = (select auth.uid())
  );
$$;

alter policy arquivo_membro on public.arquivo using (
  case
    when categoria = 'bilhete_original' then
      interno.tem_papel(bolao_id, array['organizador', 'coorganizador'])
    when categoria = 'comprovante_repasse' then
      interno.tem_papel(bolao_id, array['organizador']) or public.comprovante_repasse_visivel(id)
    when categoria = 'comprovante' then
      interno.tem_papel(bolao_id, array['organizador'])
      or enviado_por = (select p.id from public.perfil p where p.auth_id = (select auth.uid()))
    else interno.tem_papel(bolao_id, array['organizador', 'coorganizador', 'participante'])
  end
);

create function public.declarar_repasse(p_premio_participante_id uuid, p_comprovante_id uuid, p_chave text)
returns public.premio_participante
language plpgsql security definer
set search_path = ''
as $$
declare
  b public.bolao;
  r public.rateio;
  pp public.premio_participante;
  v_ator uuid;
  v_destinatario uuid;
  v_versao int;
  v_envio bigint;
begin
  select r0.* into r from public.rateio r0 join public.premio_participante p0 on p0.rateio_id = r0.id
    where p0.id = p_premio_participante_id;
  if not found then perform interno.falhar('sem_permissao'); end if;
  perform public.exigir_papel(r.bolao_id, array['organizador']);
  b := public.travar_bolao(r.bolao_id);
  v_ator := interno.perfil_atual();
  select * into pp from public.premio_participante where id = p_premio_participante_id;
  if not public.executar_idempotente(p_chave, 'declarar_repasse:' || pp.id,
    pg_catalog.jsonb_build_object('comprovante_id', p_comprovante_id)) then
    return pp;
  end if;
  if b.estado <> 'rateado' or pp.estado not in ('a_pagar', 'contestado') then
    perform interno.falhar('estado_invalido');
  end if;
  if not exists (
    select 1 from public.resultado where id = r.resultado_id and concurso_id = b.concurso_id and estado = 'oficial'
  ) then
    perform interno.falhar('resultado_retificado');
  end if;
  if not exists (
    select 1 from public.arquivo where id = p_comprovante_id and bolao_id = b.id
      and categoria = 'comprovante_repasse' and enviado_por = v_ator
  ) or exists (
    select 1 from public.evento_auditoria e where e.bolao_id = b.id and e.tipo = 'premio_enviado'
      and e.dados_publicaveis ->> 'comprovante_id' = p_comprovante_id::text
  ) then
    perform interno.falhar('comprovante_obrigatorio');
  end if;
  select p.perfil_id, priv.versao_pix into v_destinatario, v_versao
    from public.participante p left join public.participante_privado priv on priv.participante_id = p.id
    where p.id = pp.participante_id;
  update public.premio_participante
    set estado = 'enviado', enviado_em = interno.agora(), pix_versao = v_versao,
      comprovante_id = p_comprovante_id, declarado_por = v_ator, contestacao_motivo = null
    where id = pp.id returning * into pp;
  v_envio := public.registrar_evento(b.id, 'premio_enviado', v_ator, pg_catalog.jsonb_build_object(
    'premio_participante_id', pp.id, 'comprovante_id', p_comprovante_id
  ));
  if v_destinatario is not null then
    perform interno.enfileirar_aviso(v_destinatario, 'premio_enviado', b.id, 'premio:' || pp.id || ':enviado:' || v_envio);
  end if;
  perform realtime.send('{}'::jsonb, 'rateio', 'bolao:' || b.id, true);
  return pp;
end;
$$;

create function interno.travar_meu_repasse(p_premio_id uuid)
returns public.bolao
language plpgsql security definer
set search_path = ''
as $$
declare v_bolao uuid; v_perfil uuid;
begin
  -- perfil fora da consulta: o plpgsql_check (db lint) avalia funcoes estaveis no WHERE
  v_perfil := interno.perfil_atual();
  select p.bolao_id into v_bolao from public.premio_participante pp
  join public.participante p on p.id = pp.participante_id
  where pp.id = p_premio_id and p.perfil_id = v_perfil;
  if not found then perform interno.falhar('sem_permissao'); end if;
  return public.travar_bolao(v_bolao);
end;
$$;

create function public.confirmar_recebimento(p_premio_participante_id uuid)
returns public.premio_participante
language plpgsql security definer
set search_path = ''
as $$
declare
  b public.bolao := interno.travar_meu_repasse(p_premio_participante_id);
  pp public.premio_participante;
  v_nome text;
  v_total bigint;
  v_confirmadas bigint;
begin
  select * into pp from public.premio_participante where id = p_premio_participante_id;
  if pp.estado = 'recebido' then return pp; end if;
  if b.estado <> 'rateado' or pp.estado not in ('enviado','contestado') then
    perform interno.falhar('estado_invalido');
  end if;
  update public.premio_participante
    set estado = 'recebido', recebido_em = interno.agora()
    where id = pp.id returning * into pp;
  perform public.registrar_evento(b.id, 'premio_recebido', interno.perfil_atual(),
    pg_catalog.jsonb_build_object('premio_participante_id', pp.id));

  select nome_curto into v_nome from public.participante where id = pp.participante_id;
  select pg_catalog.count(*), pg_catalog.count(*) filter (where p.estado = 'recebido')
    into v_total, v_confirmadas
    from public.premio_cota pc join public.premio_participante p
      on p.rateio_id = pc.rateio_id and p.participante_id = pc.titular_id
    where pc.rateio_id = pp.rateio_id;
  perform interno.enfileirar_aviso(b.organizador_id, 'premio_recebido', b.id, 'premio:' || pp.id || ':recebido',
    pg_catalog.jsonb_build_object('nome', v_nome, 'total', v_total, 'cotas_encerradas', v_confirmadas));
  perform interno.encerrar_bolao(b.id);
  perform realtime.send('{}'::jsonb, 'rateio', 'bolao:' || b.id, true);
  return pp;
end;
$$;

create function public.contestar_repasse(p_premio_participante_id uuid, p_motivo text)
returns public.premio_participante
language plpgsql security definer
set search_path = ''
as $$
declare
  b public.bolao := interno.travar_meu_repasse(p_premio_participante_id);
  pp public.premio_participante;
  v_motivo text := pg_catalog.btrim(p_motivo);
  v_evento bigint;
begin
  select * into pp from public.premio_participante where id = p_premio_participante_id;
  if b.estado <> 'rateado' or pp.estado <> 'enviado' then perform interno.falhar('estado_invalido'); end if;
  if v_motivo is null or pg_catalog.char_length(v_motivo) not between 5 and 500 then
    perform interno.falhar('motivo_invalido');
  end if;
  update public.premio_participante set estado = 'contestado', contestacao_motivo = v_motivo
    where id = pp.id returning * into pp;
  v_evento := public.registrar_evento(b.id, 'repasse_contestado', interno.perfil_atual(),
    pg_catalog.jsonb_build_object('premio_participante_id', pp.id));
  perform interno.enfileirar_aviso(b.organizador_id, 'repasse_contestado', b.id,
    'premio:' || pp.id || ':contestado:' || v_evento);
  perform realtime.send('{}'::jsonb, 'rateio', 'bolao:' || b.id, true);
  return pp;
end;
$$;

comment on function public.comprovante_repasse_visivel(uuid) is 'rpc:autenticado';
comment on function public.declarar_repasse(uuid, uuid, text) is 'rpc:autenticado';
comment on function public.confirmar_recebimento(uuid) is 'rpc:autenticado';
comment on function public.contestar_repasse(uuid, text) is 'rpc:autenticado';
revoke execute on function interno.encerrar_bolao(uuid), interno.travar_meu_repasse(uuid),
  public.comprovante_repasse_visivel(uuid), public.declarar_repasse(uuid, uuid, text),
  public.confirmar_recebimento(uuid), public.contestar_repasse(uuid, text) from public, anon, authenticated;
grant execute on function interno.encerrar_bolao(uuid) to service_role;
grant execute on function public.comprovante_repasse_visivel(uuid), public.declarar_repasse(uuid, uuid, text),
  public.confirmar_recebimento(uuid), public.contestar_repasse(uuid, text) to authenticated;
