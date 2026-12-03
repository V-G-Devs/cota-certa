create or replace function interno.encerrar_bolao(p_bolao_id uuid)
returns boolean
language plpgsql security definer
set search_path = ''
as $$
declare
  b public.bolao := public.travar_bolao(p_bolao_id);
  v_resultado uuid;
  v_rateio uuid;
  v_motivo text;
  v_dias int;
begin
  if b.registro_nao_declarado_em is not null then return false; end if;
  if b.estado = 'sorteado' then
    select r.id into v_resultado from public.resultado r join public.resultado_aplicacao a
      on a.resultado_id = r.id and a.estado = 'oficial'
    where r.concurso_id = b.concurso_id and r.estado = 'oficial' and a.bolao_id = b.id;
    if v_resultado is null
      or interno.contagens_premio(b.id, v_resultado) <> '{"sena":0,"quina":0,"quadra":0}'::jsonb then
      return false;
    end if;
    v_motivo := 'sem_premio';
  elsif b.estado = 'rateado' then
    select id into v_rateio from public.rateio where bolao_id = b.id and estado = 'confirmado';
    if not exists (select 1 from public.premio_participante where rateio_id = v_rateio) then return false; end if;
    v_dias := coalesce(((public.config_vigente(b.id)).politicas_prazo ->> 'encerrar_sem_recebi_dias')::int, 15);
    if exists (
      select 1 from public.premio_participante pp where pp.rateio_id = v_rateio
        and not (pp.estado = 'recebido' or (
          pp.estado = 'enviado' and pp.comprovante_id is not null and pp.enviado_em is not null
          and pp.enviado_em + pg_catalog.make_interval(days => v_dias) < interno.agora()
        ))
    ) then return false; end if;

    update public.premio_participante set nao_confirmado_pelo_participante = true
      where rateio_id = v_rateio and estado = 'enviado';
    v_motivo := case when found then 'prazo_sem_recebi' else 'todos_recebidos' end;
  else
    return false;
  end if;

  update public.bolao set estado = 'encerrado' where id = b.id;
  perform public.registrar_evento(b.id, 'bolao_encerrado', null, pg_catalog.jsonb_build_object('motivo', v_motivo));
  perform interno.enfileirar_aviso_membros(b.id, 'bolao_encerrado', 'bolao:' || b.id || ':encerrado',
    '{}', array['participante','organizador','coorganizador']);
  perform realtime.send('{"estado":"encerrado"}'::jsonb, 'rateio', 'bolao:' || b.id, true);
  return true;
end;
$$;

create function interno.rotina_premios(p_agora timestamptz)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  item record;
  v_dia date;
  v_dias int;
  v_ate int;
  v_encerrados int := 0;
begin
  for item in
    select b.id, pp.id as premio_id, p.perfil_id, priv.pix_premio_cifrado, c.fuso,
      r.confirmado_em, (public.config_vigente(b.id)).politicas_prazo as politica,
      co.perfil_id as coorganizador
    from public.bolao b join public.rateio r on r.bolao_id = b.id and r.estado = 'confirmado'
    join public.premio_participante pp on pp.rateio_id = r.id and pp.estado = 'a_pagar'
    join public.participante p on p.id = pp.participante_id
    join public.concurso c on c.id = b.concurso_id
    left join public.participante_privado priv on priv.participante_id = p.id
    left join public.bolao_papel co on co.bolao_id = b.id and co.papel = 'coorganizador' and co.ativo
    where b.estado = 'rateado'
  loop
    v_dia := (p_agora at time zone item.fuso)::date;
    v_dias := coalesce((item.politica ->> 'prazo_repasse_dias')::int, 5);
    if item.pix_premio_cifrado is null then
      perform interno.enfileirar_aviso(item.perfil_id, 'chave_premio_pendente', item.id,
        'premio:' || item.premio_id || ':chave:' || v_dia::text);
    end if;
    if p_agora > item.confirmado_em + pg_catalog.make_interval(days => v_dias) then
      perform interno.enfileirar_aviso(item.perfil_id, 'premio_pendente', item.id,
        'premio:' || item.premio_id || ':pendente:' || v_dia::text);
      perform interno.enfileirar_aviso(item.coorganizador, 'premio_pendente', item.id,
        'premio:' || item.premio_id || ':escalada');
    end if;
  end loop;

  for item in
    select b.id, b.organizador_id, c.sorteio_previsto_em, c.fuso, a.aplicado_em,
      (public.config_vigente(b.id)).prazo_resgate_dias as resgate,
      (public.config_vigente(b.id)).politicas_prazo as politica
    from public.bolao b join public.concurso c on c.id = b.concurso_id
    join public.resultado r on r.concurso_id = b.concurso_id and r.estado = 'oficial'
    join public.resultado_aplicacao a on a.bolao_id = b.id and a.resultado_id = r.id and a.estado = 'oficial'
    where b.estado = 'sorteado' and b.registro_nao_declarado_em is null
      and interno.contagens_premio(b.id, r.id) <> '{"sena":0,"quina":0,"quadra":0}'::jsonb
  loop
    v_dia := (p_agora at time zone item.fuso)::date;
    v_dias := coalesce((item.politica ->> 'prazo_repasse_dias')::int, 5);
    if p_agora >= item.aplicado_em + pg_catalog.make_interval(days => v_dias) then
      perform interno.enfileirar_aviso(item.organizador_id, 'rateio_pendente', item.id,
        'bolao:' || item.id || ':rateio_pendente:' || v_dia::text);
    end if;
    v_ate := (item.sorteio_previsto_em at time zone item.fuso)::date + item.resgate - v_dia;
    if v_ate in (30, 15, 5) then
      perform interno.enfileirar_aviso(item.organizador_id, 'prazo_resgate', item.id,
        'bolao:' || item.id || ':resgate:' || v_dia::text,
        pg_catalog.jsonb_build_object('dias', v_ate));
    end if;
  end loop;

  for item in
    select id from public.bolao where estado in ('sorteado','rateado') order by id
  loop
    if interno.encerrar_bolao(item.id) then v_encerrados := v_encerrados + 1; end if;
  end loop;
  return pg_catalog.jsonb_build_object('encerrados', v_encerrados);
end;
$$;

create function interno.boloes_para_estimar(p_limite int default 50)
returns setof uuid
language sql stable security definer
set search_path = ''
as $$
  select b.id from public.bolao b
  join public.resultado r on r.concurso_id = b.concurso_id and r.estado = 'oficial'
  join public.resultado_aplicacao a on a.bolao_id = b.id and a.resultado_id = r.id and a.estado = 'oficial'
  join public.lista_jogos l on l.bolao_id = b.id and l.selada_em is not null
  where b.estado = 'sorteado' and b.registro_nao_declarado_em is null
    and interno.contagens_premio(b.id, r.id) <> '{"sena":0,"quina":0,"quadra":0}'::jsonb
    and interno.cotas_do_rateio(l.fechamento_id) <> '[]'::jsonb
    and not exists (
      select 1 from public.rateio rt where rt.bolao_id = b.id and rt.resultado_id = r.id and rt.estado = 'estimado'
    )
  order by a.aplicado_em, b.id
  limit greatest(coalesce(p_limite, 50), 0);
$$;

create function interno.disparar_estimativas_rateio()
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_bolao uuid;
  v_url text;
  v_token text;
  item record;
begin
  -- Sem prêmio encerra no mesmo ciclo de dois minutos das estimativas.
  for item in
    select b.id, r.id as resultado_id, l.fechamento_id,
      interno.contagens_premio(b.id, r.id) as contagens
    from public.bolao b
    join public.resultado r on r.concurso_id = b.concurso_id and r.estado = 'oficial'
    join public.resultado_aplicacao a on a.bolao_id = b.id and a.resultado_id = r.id and a.estado = 'oficial'
    join public.lista_jogos l on l.bolao_id = b.id and l.selada_em is not null
    where b.estado = 'sorteado' and b.registro_nao_declarado_em is null
    order by b.id
  loop
    if item.contagens = '{"sena":0,"quina":0,"quadra":0}'::jsonb then
      perform interno.encerrar_bolao(item.id);
    elsif interno.cotas_do_rateio(item.fechamento_id) = '[]'::jsonb then
      perform interno.abrir_ocorrencia_sistema(item.id, 'resultado_equipe', 'alta',
        pg_catalog.jsonb_build_object('motivo', 'sem_cotas_elegiveis', 'resultado_id', item.resultado_id));
    end if;
  end loop;

  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'url_funcoes' limit 1;
  select decrypted_secret into v_token from vault.decrypted_secrets
    where name in ('token_tarefas', 'token_servico')
    order by case name when 'token_tarefas' then 0 else 1 end limit 1;
  if nullif(v_url, '') is null or nullif(v_token, '') is null then return; end if;
  for v_bolao in select * from interno.boloes_para_estimar() loop
    perform net.http_post(
      url := pg_catalog.rtrim(v_url, '/') || '/processar_rateio',
      body := pg_catalog.jsonb_build_object('bolao_id', v_bolao, 'modo', 'estimativa'),
      headers := pg_catalog.jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || v_token)
    );
  end loop;
end;
$$;

revoke execute on function interno.rotina_premios(timestamptz), interno.boloes_para_estimar(int),
  interno.disparar_estimativas_rateio() from public, anon, authenticated;
grant execute on function interno.rotina_premios(timestamptz), interno.boloes_para_estimar(int),
  interno.disparar_estimativas_rateio() to service_role;

-- A rota G03 já aberta recebe a estimativa assim que a transação confirma.
create function interno.publicar_estimativa_rateio()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform realtime.send('{"estado":"estimado"}'::jsonb, 'rateio', 'bolao:' || new.bolao_id, true);
  return new;
end;
$$;

create trigger publicar_estimativa_rateio after insert on public.rateio
  for each row when (new.estado = 'estimado')
  execute function interno.publicar_estimativa_rateio();
revoke execute on function interno.publicar_estimativa_rateio() from public, anon, authenticated;

select cron.schedule('premios_rotina', '0 13 * * *', 'select interno.rotina_premios(pg_catalog.now())');
select cron.schedule('rateio_estimar', '*/2 * * * *', 'select interno.disparar_estimativas_rateio()');
