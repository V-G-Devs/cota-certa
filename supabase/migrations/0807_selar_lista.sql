-- F08.8: selar_lista manual e automático no selo_limite_em (D-02, D-08, D-13.2, D-13.3, D-14.6).
-- O selo é calculado dentro do banco (interno.canonico_lista_v1 + extensions.digest) na mesma
-- transação do estado, da revelação da semente e do evento lista_selada (reconciliação item 15).

-- Verificação do Passe (D-08/D-09): lê config_loteria.flags via interno.recurso_ligado.
-- A F16 substitui o corpo com as regras D-06/D-09 quando o Passe for ligado.
create function interno.verificar_passe_no_selo(p_bolao_id uuid, p_origem text)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not interno.recurso_ligado(p_bolao_id, 'passe_ligado') then
    return;
  end if;
  perform interno.falhar('passe_ligado_sem_suporte');
end;
$$;

-- Corpo comum do selo (manual pelo organizador ou automático no limite pelo pg_cron).
create function interno.selar(p_bolao_id uuid, p_lista_id uuid, p_origem text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_fech public.fechamento;
  v_selada public.lista_jogos;
  v_ultima public.lista_jogos;
  v_qtd_jogos int;
  v_selada_em timestamptz;
  v_canonico text;
  v_hash bytea;
  v_codigo text;
  v_semente bytea;
  v_ator uuid := null;
begin
  if p_origem is null or p_origem not in ('manual', 'automatico') then
    perform interno.falhar('campo_invalido');
  end if;

  b := public.travar_bolao(p_bolao_id);

  -- Idempotência (Review Focus 1): se já existe lista selada, devolve o mesmo resultado sem novo evento.
  select l.* into v_selada
    from public.lista_jogos l
   where l.bolao_id = p_bolao_id and l.selada_em is not null
   limit 1;
  if found then
    return pg_catalog.jsonb_build_object(
      'lista_id', v_selada.id,
      'hash', pg_catalog.encode(v_selada.hash, 'hex'),
      'codigo_publico', v_selada.codigo_publico,
      'selada_em', interno.instante_utc(v_selada.selada_em),
      'origem', v_selada.origem_selo
    );
  end if;

  if b.estado <> 'fechado' then
    perform interno.falhar('estado_invalido');
  end if;

  select f.* into v_fech
    from public.fechamento f
   where f.bolao_id = p_bolao_id;
  if not found then
    perform interno.falhar('estado_invalido');
  end if;

  if v_fech.finalizado_em is null then
    perform interno.falhar('conciliacao_em_andamento');
  end if;

  select l.* into v_ultima
    from public.lista_jogos l
   where l.bolao_id = p_bolao_id
     and l.base = 'final'
     and l.base_hash = v_fech.base_final_hash
   order by l.versao desc
   limit 1;
  if not found then
    perform interno.falhar('candidata_final_pendente');
  end if;

  if p_lista_id is distinct from v_ultima.id then
    perform interno.falhar('candidata_desatualizada');
  end if;

  select pg_catalog.count(*)::int into v_qtd_jogos
    from public.jogo j
   where j.lista_id = v_ultima.id;

  if v_qtd_jogos = 0 then
    perform interno.falhar('sem_jogos_para_selar');
  end if;

  perform interno.verificar_passe_no_selo(p_bolao_id, p_origem);

  v_selada_em := pg_catalog.date_trunc('second', interno.agora());
  v_canonico := interno.canonico_lista_v1(v_ultima.id, v_selada_em);
  v_hash := extensions.digest(pg_catalog.convert_to(v_canonico, 'UTF8'), 'sha256');
  v_codigo := interno.codigo_publico(v_hash);
  v_semente := interno.semente_do_bolao(p_bolao_id);

  -- Único UPDATE permitido em lista_jogos pelo trigger de imutabilidade (selada_em: null -> preenchido).
  update public.lista_jogos l
     set selada_em = v_selada_em,
         origem_selo = p_origem,
         lista_canonica = v_canonico,
         hash = v_hash,
         codigo_publico = v_codigo,
         semente_revelada = v_semente
   where l.id = v_ultima.id;

  update public.bolao
     set estado = 'montado'
   where id = p_bolao_id;

  if p_origem = 'manual' and auth.uid() is not null then
    select p.id into v_ator from public.perfil p where p.auth_id = auth.uid();
  end if;

  perform public.registrar_evento(
    p_bolao_id,
    'lista_selada',
    v_ator,
    pg_catalog.jsonb_build_object(
      'hash', pg_catalog.encode(v_hash, 'hex'),
      'codigo_publico', v_codigo,
      'selada_em', interno.instante_utc(v_selada_em),
      'origem', p_origem,
      'jogos', v_qtd_jogos,
      'custo_ct', v_ultima.custo_ct,
      'semente_hex', pg_catalog.encode(v_semente, 'hex')
    )
  );

  perform interno.enfileirar_aviso_membros(
    p_bolao_id,
    'jogos_selados',
    'lista:' || v_ultima.id::text || ':selada',
    pg_catalog.jsonb_build_object('jogos', v_qtd_jogos, 'codigo_publico', v_codigo),
    array['participante', 'coorganizador', 'organizador']
  );

  perform realtime.send(
    pg_catalog.jsonb_build_object('versao', v_ultima.versao, 'selada', true),
    'fechamento',
    'bolao:' || p_bolao_id::text,
    true
  );

  return pg_catalog.jsonb_build_object(
    'lista_id', v_ultima.id,
    'hash', pg_catalog.encode(v_hash, 'hex'),
    'codigo_publico', v_codigo,
    'selada_em', interno.instante_utc(v_selada_em),
    'origem', p_origem
  );
end;
$$;

create function public.selar_lista(p_bolao_id uuid, p_lista_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.travar_bolao(p_bolao_id);
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  return interno.selar(p_bolao_id, p_lista_id, 'manual');
end;
$$;

comment on function public.selar_lista(uuid, uuid) is 'rpc:autenticado';

-- Job pg_cron: sela automaticamente no selo_limite_em, alerta equipe se faltar candidata final
-- (Review Focus 2) e avisa organizador se 0 jogos (D-13.3).
create function interno.selar_vencidos()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  v_lista public.lista_jogos;
  v_qtd_jogos int;
  v_n int := 0;
begin
  for r in
    select b.id as bolao_id, b.organizador_id, b.selo_limite_em, f.base_final_hash
      from public.bolao b
      join public.fechamento f on f.bolao_id = b.id
     where b.estado = 'fechado'
       and f.finalizado_em is not null
       and b.selo_limite_em is not null
       and b.selo_limite_em <= interno.agora()
     order by b.selo_limite_em, b.id
  loop
    select l.* into v_lista
      from public.lista_jogos l
     where l.bolao_id = r.bolao_id
       and l.base = 'final'
       and l.base_hash = r.base_final_hash
     order by l.versao desc
     limit 1;

    if not found then
      -- Candidata final ainda não chegou: espera o sweep repedir_montagens e alerta a equipe (F15.2).
      perform interno.abrir_ocorrencia_sistema(
        r.bolao_id,
        'alerta_montado',
        'critica',
        pg_catalog.jsonb_build_object(
          'motivo', 'sem_candidata_final',
          'selo_limite_em', interno.instante_utc(r.selo_limite_em)
        )
      );
      continue;
    end if;

    select pg_catalog.count(*)::int into v_qtd_jogos
      from public.jogo j
     where j.lista_id = v_lista.id;

    if v_qtd_jogos = 0 then
      -- Zero jogos não sela (D-13.3): grava evento uma vez e avisa organizador.
      if not exists (
        select 1 from public.evento_auditoria e
         where e.bolao_id = r.bolao_id and e.tipo = 'selo_impossivel_sem_jogos'
      ) then
        perform public.registrar_evento(r.bolao_id, 'selo_impossivel_sem_jogos', null, '{}'::jsonb);
      end if;
      perform interno.enfileirar_aviso(
        r.organizador_id,
        'selo_impossivel_sem_jogos',
        r.bolao_id,
        'bolao:' || r.bolao_id::text || ':sem_jogos'
      );
      continue;
    end if;

    begin
      perform interno.selar(r.bolao_id, v_lista.id, 'automatico');
      v_n := v_n + 1;
    exception when others then
      perform interno.abrir_ocorrencia_sistema(
        r.bolao_id,
        'alerta_montado',
        'critica',
        pg_catalog.jsonb_build_object(
          'motivo', 'erro_selo_automatico',
          'erro', sqlerrm,
          'selo_limite_em', interno.instante_utc(r.selo_limite_em)
        )
      );
    end;
  end loop;
  return v_n;
end;
$$;

revoke execute on function
  interno.verificar_passe_no_selo(uuid, text),
  interno.selar(uuid, uuid, text),
  interno.selar_vencidos()
  from public, anon, authenticated;

grant execute on function
  interno.selar(uuid, uuid, text),
  interno.selar_vencidos()
  to service_role;

revoke execute on function public.selar_lista(uuid, uuid) from public, anon, authenticated;
grant execute on function public.selar_lista(uuid, uuid) to authenticated;

select cron.schedule('selar_no_limite', '* * * * *', 'select interno.selar_vencidos()');
