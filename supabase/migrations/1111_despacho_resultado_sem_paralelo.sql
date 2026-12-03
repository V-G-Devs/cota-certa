-- F11 (revisão): os jobs de buscar e de processar o resultado não despacham o mesmo trabalho duas vezes
-- em paralelo. O pg_cron não sobrepõe o mesmo job, mas o despacho só enfileira o pg_net: a Edge do minuto
-- anterior (ou a chamada imediata do painel_resultado depois da dupla confirmação) ainda pode estar
-- trabalhando quando o próximo minuto despacha o mesmo lote. Cada despacho agora reserva o trabalho por um
-- prazo curto (busca: 50 s por concurso; processamento: 3 min por bolão, versão e estado). A reserva é
-- atômica (insert … on conflict … where) e vence sozinha, então uma Edge que cai no meio é repetida depois.
-- aplicar_resultado continua idempotente e com trava do bolão: a reserva evita trabalho duplicado, não é a
-- única proteção.

create table public.resultado_despacho (
  chave text primary key,
  despachado_em timestamptz not null
);

alter table public.resultado_despacho enable row level security;
revoke all on public.resultado_despacho from public, anon, authenticated, service_role, cota_equipe;

create function interno.reservar_despacho_resultado(p_chave text, p_prazo interval)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_agora timestamptz := interno.agora();
begin
  insert into public.resultado_despacho as d (chave, despachado_em)
  values (p_chave, v_agora)
  on conflict (chave) do update
    set despachado_em = excluded.despachado_em
    where d.despachado_em <= excluded.despachado_em - p_prazo;
  return found;
end;
$$;

create function interno.reservar_busca_resultado(p_concurso_id uuid)
returns boolean
language sql
security definer
set search_path = ''
as $$
  select interno.reservar_despacho_resultado('buscar:' || p_concurso_id::text, interval '50 seconds');
$$;

create function interno.reservar_processamento_resultado(
  p_limite int default 50,
  p_concurso_id uuid default null
)
returns table (
  bolao_id uuid,
  resultado_id uuid
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_item record;
  v_total int := 0;
  v_limite int := greatest(coalesce(p_limite, 50), 1);
begin
  for v_item in
    select p.bolao_id, p.resultado_id, r.estado
      from interno.boloes_para_processar(2147483647) p
      join public.resultado r on r.id = p.resultado_id
      join public.bolao b on b.id = p.bolao_id
     where p_concurso_id is null or b.concurso_id = p_concurso_id
     order by p.bolao_id
  loop
    exit when v_total >= v_limite;
    if interno.reservar_despacho_resultado(
         'processar:' || v_item.bolao_id::text || ':' || v_item.resultado_id::text || ':' || v_item.estado,
         interval '3 minutes'
       ) then
      bolao_id := v_item.bolao_id;
      resultado_id := v_item.resultado_id;
      v_total := v_total + 1;
      return next;
    end if;
  end loop;
end;
$$;

-- Lê url_funcoes e token_tarefas (com fallback para token_servico) do Vault e chama buscar_resultado.
create or replace function interno.disparar_busca_resultado()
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
    -- Uma busca por concurso de cada vez (a Edge anterior pode ainda estar esperando as fontes).
    continue when not interno.reservar_busca_resultado(v_concurso.id);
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

-- Reserva o lote (sem repetir o que outra chamada já despachou) e manda para a Edge processar_resultado.
create or replace function interno.disparar_processamento_resultado()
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

  select pg_catalog.jsonb_agg(
           pg_catalog.jsonb_build_object(
             'bolao_id', p.bolao_id::text,
             'resultado_id', p.resultado_id::text
           )
         )
    into v_itens
    from interno.reservar_processamento_resultado(50) p;

  if v_itens is null then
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
  interno.reservar_despacho_resultado(text, interval),
  interno.reservar_busca_resultado(uuid),
  interno.reservar_processamento_resultado(int, uuid)
  from public, anon, authenticated;

grant execute on function
  interno.reservar_busca_resultado(uuid),
  interno.reservar_processamento_resultado(int, uuid)
  to service_role;
