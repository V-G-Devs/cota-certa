-- F08.3: fechar_bolao no horário (D-14.2), gravação da entrada canônica e entrada_hash (D-13.12),
-- cálculo dos prazos de 2 h e 4 h a partir de bolao.fecha_em (D-01, D-13.2, D-13.20),
-- avisos pela F14.1 e tarefa agendada pg_cron fechar_boloes.

-- Provisória nesta tarefa; preenchida na F08.4 com chamada pg_net para processar_lista.
create function interno.solicitar_montagem(p_bolao_id uuid, p_base text)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
begin
  return null;
end;
$$;

-- Corpo comum de fechamento (organizador ou serviço/cron).
create function interno.executar_fechamento(p_bolao_id uuid, p_ator uuid)
returns public.bolao
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_cfg public.config_loteria;
  v_agora timestamptz;
  v_conc_dur interval;
  v_selo_dur interval;
  v_abertura timestamptz;
  v_conciliacao_ate timestamptz;
  v_selo_limite_em timestamptz;
  v_entrada_canonica text;
  v_entrada_hash bytea;
  v_algoritmo constant text := 'montagem-v1';
begin
  b := public.travar_bolao(p_bolao_id);

  -- Idempotência: chamada repetida com o bolão já fechado devolve a linha sem novo evento.
  if b.estado = 'fechado' and exists (select 1 from public.fechamento f where f.bolao_id = p_bolao_id) then
    return b;
  end if;

  if b.estado <> 'aberto' then
    perform interno.falhar('estado_invalido');
  end if;

  v_agora := interno.agora();
  if b.fecha_em is null or v_agora < b.fecha_em then
    perform interno.falhar('fechamento_antes_do_horario');
  end if;

  -- Prazos sempre calculados a partir de bolao.fecha_em persistido, nunca do horário do job.
  v_cfg := public.config_vigente(p_bolao_id);
  v_conc_dur := interno.cfg_intervalo(v_cfg, 'conciliacao_duracao');
  v_selo_dur := interno.cfg_intervalo(v_cfg, 'selo_apos_fechamento');
  v_abertura := interno.cfg_instante(v_cfg, 'abertura_lotericas');

  v_conciliacao_ate := b.fecha_em + v_conc_dur;
  v_selo_limite_em := b.fecha_em + v_selo_dur;

  if v_selo_limite_em <= v_conciliacao_ate or v_selo_limite_em >= v_abertura then
    perform interno.falhar('configuracao_invalida');
  end if;

  v_entrada_canonica := interno.canonico_entrada_v1(p_bolao_id);
  v_entrada_hash := extensions.digest(pg_catalog.convert_to(v_entrada_canonica, 'UTF8'), 'sha256');

  update public.bolao
     set estado = 'fechado',
         fechado_em = v_agora,
         conciliacao_ate = v_conciliacao_ate,
         selo_limite_em = v_selo_limite_em
   where id = p_bolao_id
   returning * into b;

  insert into public.fechamento (
    bolao_id, corte_em, entrada_canonica, entrada_hash, algoritmo_versao
  )
  values (
    p_bolao_id, v_agora, v_entrada_canonica, v_entrada_hash, v_algoritmo
  );

  -- Evento entra na cadeia antes de qualquer candidata (§8.2).
  perform public.registrar_evento(
    p_bolao_id,
    'bolao_fechado',
    p_ator,
    pg_catalog.jsonb_build_object(
      'fecha_em', interno.instante_utc(b.fecha_em),
      'conciliacao_ate', interno.instante_utc(v_conciliacao_ate),
      'selo_limite_em', interno.instante_utc(v_selo_limite_em),
      'entrada_hash', pg_catalog.encode(v_entrada_hash, 'hex'),
      'algoritmo_versao', v_algoritmo
    )
  );

  perform interno.enfileirar_aviso_membros(
    p_bolao_id,
    'bolao_fechado',
    'bolao:' || p_bolao_id::text || ':fechado',
    pg_catalog.jsonb_build_object('conciliacao_ate', interno.instante_utc(v_conciliacao_ate)),
    array['participante', 'coorganizador']
  );

  perform interno.enfileirar_aviso(
    b.organizador_id,
    'conciliacao_aberta',
    p_bolao_id,
    'bolao:' || p_bolao_id::text || ':fechado',
    pg_catalog.jsonb_build_object('conciliacao_ate', interno.instante_utc(v_conciliacao_ate))
  );

  perform interno.solicitar_montagem(p_bolao_id, 'provisoria');

  return b;
end;
$$;

create function public.fechar_bolao(p_bolao_id uuid)
returns public.bolao
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
begin
  perform public.travar_bolao(p_bolao_id);
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  b := interno.executar_fechamento(p_bolao_id, interno.perfil_atual());
  -- Nunca expor semente_cifrada no retorno ao cliente.
  b.semente_cifrada := null;
  return b;
end;
$$;

comment on function public.fechar_bolao(uuid) is 'rpc:autenticado';

create function interno.fechar_bolao_servico(p_bolao_id uuid)
returns public.bolao
language plpgsql
security definer
set search_path = ''
as $$
begin
  return interno.executar_fechamento(p_bolao_id, null);
end;
$$;

create function interno.fechar_vencidos()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  v_n int := 0;
begin
  for r in
    select b.id
      from public.bolao b
     where b.estado = 'aberto'
       and b.fecha_em is not null
       and b.fecha_em <= interno.agora()
     order by b.fecha_em, b.id
  loop
    begin
      perform interno.fechar_bolao_servico(r.id);
      v_n := v_n + 1;
    exception when others then
      -- Um bolão com erro de configuração não derruba o fechamento dos demais.
      null;
    end;
  end loop;
  return v_n;
end;
$$;

revoke execute on function
  interno.solicitar_montagem(uuid, text),
  interno.executar_fechamento(uuid, uuid),
  interno.fechar_bolao_servico(uuid),
  interno.fechar_vencidos()
  from public, anon, authenticated;

grant execute on function
  interno.solicitar_montagem(uuid, text),
  interno.fechar_bolao_servico(uuid),
  interno.fechar_vencidos()
  to service_role;

revoke execute on function public.fechar_bolao(uuid) from public, anon, authenticated;
grant execute on function public.fechar_bolao(uuid) to authenticated;

select cron.schedule('fechar_boloes', '* * * * *', 'select interno.fechar_vencidos()');
