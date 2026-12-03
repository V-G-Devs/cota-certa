-- F10.5: ancoragem do histórico com carimbo de tempo externo (RFC 3161).
-- Trigger em evento_auditoria enfileira carimbo; Edge `carimbar_historico` consome via pg_cron + Vault.

create function interno.enfileirar_carimbo_trg()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.tipo in ('lista_selada', 'foto_publicada', 'foto_substituida', 'registro_concluido') then
    insert into public.carimbo_tempo (bolao_id, seq, hash_ancorado, estado, proxima_tentativa_em)
    values (new.bolao_id, new.seq, new.hash, 'pendente', interno.agora())
    on conflict (bolao_id, seq) do nothing;
  end if;
  return new;
end;
$$;

create trigger enfileirar_carimbo
  after insert on public.evento_auditoria
  for each row execute function interno.enfileirar_carimbo_trg();

-- Enfileira eventos desses tipos já existentes sem carimbo (bolões selados antes da F10).
insert into public.carimbo_tempo (bolao_id, seq, hash_ancorado, estado, proxima_tentativa_em)
select e.bolao_id, e.seq, e.hash, 'pendente', pg_catalog.now()
  from public.evento_auditoria e
 where e.tipo in ('lista_selada', 'foto_publicada', 'foto_substituida', 'registro_concluido')
on conflict (bolao_id, seq) do nothing;

create function interno.carimbos_pendentes(p_limite int default 20)
returns setof public.carimbo_tempo
language sql
security definer
set search_path = ''
as $$
  select c.*
    from public.carimbo_tempo c
   where c.estado in ('pendente', 'erro')
     and c.proxima_tentativa_em <= interno.agora()
   order by c.proxima_tentativa_em asc, c.seq asc
   limit greatest(coalesce(p_limite, 20), 1)
   for update skip locked;
$$;

create function interno.gravar_carimbo(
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
begin
  if p_token is null or pg_catalog.octet_length(p_token) = 0 then
    perform interno.falhar('campo_invalido', 'token');
  end if;

  update public.carimbo_tempo c
     set estado = 'carimbado',
         emissor = coalesce(nullif(pg_catalog.btrim(p_emissor), ''), 'tsa'),
         token = p_token,
         carimbado_em = coalesce(p_carimbado_em, interno.agora()),
         ultimo_erro = null
   where c.id = p_id
  returning c.bolao_id, c.seq into v_bolao_id, v_seq;

  if not found then
    perform interno.falhar('carimbo_inexistente');
  end if;

  -- O carimbo da ponta cobre toda a cadeia anterior: vincula bilhetes ainda sem carimbo até v_seq.
  update public.bilhete b
     set carimbo_id = p_id
   where b.bolao_id = v_bolao_id
     and b.evento_seq <= v_seq
     and b.carimbo_id is null;
end;
$$;

create function interno.falhar_carimbo(p_id uuid, p_erro text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_agora timestamptz := interno.agora();
begin
  update public.carimbo_tempo c
     set estado = 'erro',
         tentativas = c.tentativas + 1,
         ultimo_erro = pg_catalog.left(coalesce(p_erro, 'erro_tsa'), 500),
         proxima_tentativa_em = v_agora + pg_catalog.make_interval(
           mins => least((pg_catalog.power(2, least(c.tentativas + 1, 10)))::int, 60)
         )
   where c.id = p_id;

  if not found then
    perform interno.falhar('carimbo_inexistente');
  end if;
end;
$$;

create function interno.disparar_carimbo()
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text;
  v_token text;
begin
  if not exists (
    select 1
      from public.carimbo_tempo c
     where c.estado in ('pendente', 'erro')
       and c.proxima_tentativa_em <= interno.agora()
  ) then
    return null;
  end if;

  select s.decrypted_secret into v_url
    from vault.decrypted_secrets s
   where s.name = 'url_funcoes'
   limit 1;

  select s.decrypted_secret into v_token
    from vault.decrypted_secrets s
   where s.name = 'token_servico'
   limit 1;

  if v_url is null or v_url = '' or v_token is null or v_token = '' then
    return null;
  end if;

  return net.http_post(
    url := pg_catalog.rtrim(v_url, '/') || '/carimbar_historico',
    body := '{}'::jsonb,
    headers := pg_catalog.jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || v_token
    )
  );
end;
$$;

revoke execute on function
  interno.enfileirar_carimbo_trg(),
  interno.carimbos_pendentes(int),
  interno.gravar_carimbo(uuid, text, bytea, timestamptz),
  interno.falhar_carimbo(uuid, text),
  interno.disparar_carimbo()
  from public, anon, authenticated;

grant execute on function
  interno.carimbos_pendentes(int),
  interno.gravar_carimbo(uuid, text, bytea, timestamptz),
  interno.falhar_carimbo(uuid, text),
  interno.disparar_carimbo()
  to service_role;

select cron.schedule('carimbar_historico', '* * * * *', 'select interno.disparar_carimbo()');
