-- F11.5: agendamento da busca do resultado (deve_buscar_resultado, deve_alertar_sem_resultado)
-- e do processamento dos bolões (boloes_para_processar), via pg_cron + pg_net + Vault.

create function interno.deve_buscar_resultado(
  p_concurso_id uuid,
  p_agora timestamptz
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_sorteio timestamptz;
begin
  select c.sorteio_previsto_em
    into v_sorteio
    from public.concurso c
   where c.id = p_concurso_id;
  if not found or v_sorteio is null then
    return false;
  end if;

  if exists (
    select 1
      from public.resultado r
     where r.concurso_id = p_concurso_id
       and r.estado = 'oficial'
  ) then
    return false;
  end if;

  if p_agora < v_sorteio - interval '5 minutes' then
    return false;
  end if;

  if p_agora > v_sorteio + interval '72 hours' then
    return false;
  end if;

  if p_agora <= v_sorteio + interval '2 hours' then
    return true;
  end if;

  return (extract(minute from p_agora)::int % 15) = 0;
end;
$$;

-- Verdadeiro uma única vez quando passaram 30 min do sorteio previsto sem nenhuma versão vinda da API.
create function interno.deve_alertar_sem_resultado(
  p_concurso_id uuid,
  p_agora timestamptz
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_sorteio timestamptz;
  v_ref text;
begin
  select c.sorteio_previsto_em
    into v_sorteio
    from public.concurso c
   where c.id = p_concurso_id;
  if not found or v_sorteio is null then
    return false;
  end if;

  if p_agora < v_sorteio + interval '30 minutes' then
    return false;
  end if;

  if exists (
    select 1
      from public.resultado r
     where r.concurso_id = p_concurso_id
       and (r.origem like 'api_%' or r.estado = 'oficial')
  ) then
    return false;
  end if;

  v_ref := 'concurso:' || p_concurso_id::text || ':alerta:sem_resultado_api';
  if exists (
    select 1
      from public.notificacao n
     where n.tipo = 'alerta_resultado_equipe'
       and n.referencia = v_ref
  ) then
    return false;
  end if;

  if exists (
    select 1
      from public.ocorrencia o
      join public.ocorrencia_privado op on op.ocorrencia_id = o.id
     where o.tipo = 'resultado_equipe'
       and o.origem = 'sistema'
       and op.dados ->> 'concurso_id' = p_concurso_id::text
       and op.dados ->> 'motivo' = 'sem_resultado_api'
  ) then
    return false;
  end if;

  return true;
end;
$$;

-- Bolões em registrado/sorteado/rateado/encerrado cuja versão corrente (oficial; senão última provisorio)
-- ainda não foi conferida em conferencia_jogo. Exclui bolões com registro_nao_declarado_em.
create function interno.boloes_para_processar(p_limite int default 50)
returns table (
  bolao_id uuid,
  resultado_id uuid
)
language sql
stable
security definer
set search_path = ''
as $$
  with versao_corrente as (
    select distinct on (r.concurso_id)
           r.concurso_id,
           r.id as resultado_id
      from public.resultado r
     where r.estado in ('oficial', 'provisorio')
     order by r.concurso_id,
              case when r.estado = 'oficial' then 0 else 1 end,
              r.versao desc
  )
  select b.id as bolao_id,
         vc.resultado_id
    from public.bolao b
    join versao_corrente vc on vc.concurso_id = b.concurso_id
   where b.estado in ('registrado', 'sorteado', 'rateado', 'encerrado')
     and b.registro_nao_declarado_em is null
     and not exists (
       select 1
         from public.conferencia_jogo cj
        where cj.bolao_id = b.id
          and cj.resultado_id = vc.resultado_id
     )
   order by b.id
   limit greatest(coalesce(p_limite, 50), 1);
$$;

-- Lê url_funcoes e token_tarefas (com fallback para token_servico) do Vault e chama buscar_resultado.
create function interno.disparar_busca_resultado()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_agora timestamptz := interno.agora();
  v_url text;
  v_token text;
  v_concurso record;
  v_enviados int := 0;
begin
  select s.decrypted_secret into v_url
    from vault.decrypted_secrets s
   where s.name = 'url_funcoes'
   limit 1;

  select s.decrypted_secret into v_token
    from vault.decrypted_secrets s
   where s.name in ('token_tarefas', 'token_servico')
   order by case s.name when 'token_tarefas' then 0 else 1 end
   limit 1;

  if v_url is null or v_url = '' or v_token is null or v_token = '' then
    return 0;
  end if;

  for v_concurso in
    select c.id, c.numero
      from public.concurso c
     where interno.deve_buscar_resultado(c.id, v_agora)
     order by c.id
  loop
    perform net.http_post(
      url := pg_catalog.rtrim(v_url, '/') || '/buscar_resultado',
      body := pg_catalog.jsonb_build_object(
        'concurso_id', v_concurso.id::text,
        'concurso_numero', v_concurso.numero,
        'alertar_sem_resultado', interno.deve_alertar_sem_resultado(v_concurso.id, v_agora)
      ),
      headers := pg_catalog.jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || v_token
      )
    );
    v_enviados := v_enviados + 1;
  end loop;

  return v_enviados;
end;
$$;

-- Lê lote de boloes_para_processar e despacha para a Edge processar_resultado.
create function interno.disparar_processamento_resultado()
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text;
  v_token text;
  v_itens jsonb;
begin
  select pg_catalog.jsonb_agg(
           pg_catalog.jsonb_build_object(
             'bolao_id', p.bolao_id::text,
             'resultado_id', p.resultado_id::text
           )
         )
    into v_itens
    from interno.boloes_para_processar(50) p;

  if v_itens is null then
    return null;
  end if;

  select s.decrypted_secret into v_url
    from vault.decrypted_secrets s
   where s.name = 'url_funcoes'
   limit 1;

  select s.decrypted_secret into v_token
    from vault.decrypted_secrets s
   where s.name in ('token_tarefas', 'token_servico')
   order by case s.name when 'token_tarefas' then 0 else 1 end
   limit 1;

  if v_url is null or v_url = '' or v_token is null or v_token = '' then
    return null;
  end if;

  return net.http_post(
    url := pg_catalog.rtrim(v_url, '/') || '/processar_resultado',
    body := pg_catalog.jsonb_build_object('itens', v_itens),
    headers := pg_catalog.jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || v_token
    )
  );
end;
$$;

revoke execute on function
  interno.deve_buscar_resultado(uuid, timestamptz),
  interno.deve_alertar_sem_resultado(uuid, timestamptz),
  interno.boloes_para_processar(int),
  interno.disparar_busca_resultado(),
  interno.disparar_processamento_resultado()
  from public, anon, authenticated;

grant execute on function
  interno.deve_buscar_resultado(uuid, timestamptz),
  interno.deve_alertar_sem_resultado(uuid, timestamptz),
  interno.boloes_para_processar(int),
  interno.disparar_busca_resultado(),
  interno.disparar_processamento_resultado()
  to service_role;

select cron.schedule('resultado_buscar', '* * * * *', 'select interno.disparar_busca_resultado()');
select cron.schedule('resultado_processar', '* * * * *', 'select interno.disparar_processamento_resultado()');
