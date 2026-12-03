-- F03.6: pedido de exclusão da conta (04, fluxo 2; D-14.1 L-65; D-14.7). O pedido nunca é recusado:
-- impedimentos só adiam a execução (F03.7). Protocolo + recibo permitem consultar depois que a conta
-- for apagada; o recibo é mostrado uma vez e só o hash fica guardado.

create table public.pedido_privacidade (
  id uuid primary key default gen_random_uuid(),
  perfil_id uuid null references public.perfil(id) on delete set null,
  tipo text not null default 'exclusao' check (tipo = 'exclusao'),
  protocolo text not null unique check (protocolo ~ '^PRV-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$'),
  recibo_hash bytea not null check (octet_length(recibo_hash) = 32),
  estado text not null check (estado in ('solicitado', 'agendado', 'concluido')),
  confirmado_em timestamptz not null,
  prazo_em timestamptz not null,
  liberacao_prevista timestamptz null,
  impedimentos jsonb not null default '[]' check (jsonb_typeof(impedimentos) = 'array'),
  retido jsonb null,
  concluido_em timestamptz null,
  falhas_consulta int not null default 0,
  ultima_falha_consulta_em timestamptz null,
  ultima_falha text null,
  ultima_falha_em timestamptz null
);

create unique index pedido_privacidade_um_ativo_idx on public.pedido_privacidade (perfil_id)
  where estado in ('solicitado', 'agendado');
create index pedido_privacidade_pendente_idx on public.pedido_privacidade (estado) where estado <> 'concluido';

alter table public.pedido_privacidade enable row level security;
revoke all on public.pedido_privacidade from public, anon, authenticated;
-- só colunas de acompanhamento; recibo_hash e contadores ficam fora do cliente
grant select (id, perfil_id, tipo, protocolo, estado, confirmado_em, prazo_em, liberacao_prevista, impedimentos,
  retido, concluido_em) on public.pedido_privacidade to authenticated;

create policy pedido_proprio on public.pedido_privacidade
  for select to authenticated
  using (perfil_id = (select p.id from public.perfil p where p.auth_id = auth.uid()));

-- ---------------------------------------------------------------------------------------------
-- Apoio.

-- n caracteres aleatórios em base32 Crockford (256 é múltiplo de 32: sem viés).
create function interno.base32_aleatorio(p_n int)
returns text
language sql
volatile
set search_path = ''
as $$
  select pg_catalog.string_agg(pg_catalog.substr('0123456789ABCDEFGHJKMNPQRSTVWXYZ', (pg_catalog.get_byte(b, i) % 32) + 1, 1), '' order by i)
    from (select extensions.gen_random_bytes(p_n) as b) x,
         pg_catalog.generate_series(0, p_n - 1) i;
$$;

-- Versão conservadora (F06 e F12 trocam o corpo, mesma assinatura): qualquer papel ativo de
-- organizador ou participante em bolão em andamento impede a execução agora.
create function interno.impedimentos_exclusao(p_perfil_id uuid)
returns table (bolao_id uuid, bolao_nome text, motivo text, liberacao_prevista timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select x.bolao_id, x.nome, x.motivo,
         x.sorteio_previsto_em + pg_catalog.make_interval(days => (public.config_vigente(x.bolao_id)).prazo_resgate_dias)
    from (select distinct on (b.id) b.id as bolao_id, b.nome, c.sorteio_previsto_em,
                 case bp.papel when 'organizador' then 'organiza_bolao_em_andamento'
                               else 'participa_bolao_em_andamento' end as motivo
            from public.bolao_papel bp
            join public.bolao b on b.id = bp.bolao_id
            join public.concurso c on c.id = b.concurso_id
           where bp.perfil_id = p_perfil_id and bp.ativo
             and bp.papel in ('organizador', 'participante')
             and b.estado not in ('rascunho', 'encerrado', 'cancelado')
           order by b.id, case bp.papel when 'organizador' then 1 else 2 end) x
   order by 4, 2;
$$;

create function interno.impedimentos_json(p_perfil_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
           'bolao_id', i.bolao_id, 'bolao_nome', i.bolao_nome, 'motivo', i.motivo,
           'liberacao_prevista', i.liberacao_prevista) order by i.liberacao_prevista, i.bolao_nome), '[]'::jsonb)
    from interno.impedimentos_exclusao(p_perfil_id) i;
$$;

create function interno.pedido_resumo_json(p public.pedido_privacidade)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object('protocolo', p.protocolo, 'estado', p.estado, 'prazo_em', p.prazo_em,
                                       'liberacao_prevista', p.liberacao_prevista);
$$;

-- ---------------------------------------------------------------------------------------------
-- RPCs.

create function public.consultar_impedimentos_exclusao()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_ativo jsonb;
begin
  v_id := interno.perfil_atual();
  select pg_catalog.jsonb_build_object('protocolo', pp.protocolo, 'estado', pp.estado) into v_ativo
    from public.pedido_privacidade pp
   where pp.perfil_id = v_id and pp.estado in ('solicitado', 'agendado');
  return pg_catalog.jsonb_build_object(
    'impedimentos', interno.impedimentos_json(v_id),
    'apaga_agora', pg_catalog.jsonb_build_array('nome', 'nome_curto', 'telefone', 'sessoes', 'avisos'),
    'retido', pg_catalog.jsonb_build_array('aceites_de_documentos', 'historico_dos_boloes'),
    'pedido_ativo', v_ativo);
end;
$$;

comment on function public.consultar_impedimentos_exclusao() is 'rpc:autenticado';

-- Reautenticação: login por código (amr método otp) há no máximo 10 minutos.
create function interno.autenticou_ha_pouco(p_janela interval default interval '10 minutes')
returns boolean
language sql
stable
set search_path = ''
as $$
  select exists (
    select 1
      from pg_catalog.jsonb_array_elements(
             case when pg_catalog.jsonb_typeof(auth.jwt() -> 'amr') = 'array' then auth.jwt() -> 'amr' else '[]'::jsonb end) a
     where a ->> 'method' = 'otp'
       and (a ->> 'timestamp') ~ '^[0-9]+$'
       and pg_catalog.to_timestamp((a ->> 'timestamp')::bigint) >= pg_catalog.now() - p_janela);
$$;

create function public.solicitar_exclusao(p_confirmacao text, p_chave text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_pedido public.pedido_privacidade;
  v_recibo text;
  v_prazo interval;
  v_impedimentos jsonb;
  v_resposta jsonb;
  v_tentativa int := 0;
begin
  v_id := interno.perfil_atual();
  if p_confirmacao is distinct from 'EXCLUIR' then
    perform interno.falhar('confirmacao_invalida');
  end if;
  if not interno.autenticou_ha_pouco() then
    perform interno.falhar('reautenticacao_necessaria');
  end if;
  if p_chave is null or pg_catalog.char_length(p_chave) not between 8 and 200 then
    perform interno.falhar('chave_invalida');
  end if;

  perform 1 from public.perfil p where p.id = v_id for update;

  -- pedido ativo (duplo toque, outra aba, outra chave) → mesmo protocolo, sem recibo
  select pp.* into v_pedido from public.pedido_privacidade pp
   where pp.perfil_id = v_id and pp.estado in ('solicitado', 'agendado');
  if found then
    v_resposta := interno.pedido_resumo_json(v_pedido) || '{"recibo": null}'::jsonb;
    if public.executar_idempotente(p_chave, 'solicitar_exclusao') then
      perform interno.gravar_resultado_comando(p_chave, 'solicitar_exclusao', v_resposta);
    end if;
    return v_resposta;
  end if;
  if not public.executar_idempotente(p_chave, 'solicitar_exclusao') then
    -- chave repetida sem pedido ativo (já concluído): devolve o que foi gravado, sem recibo
    return coalesce(interno.resultado_comando(p_chave, 'solicitar_exclusao'), '{}'::jsonb) || '{"recibo": null}'::jsonb;
  end if;

  begin
    v_prazo := interno.cfg_intervalo(interno.config_atual('megasena'), 'exclusao_prazo');
  exception when sqlstate 'P0001' then
    v_prazo := interval '30 days';          -- o pedido nunca é recusado (L-65)
  end;
  v_impedimentos := interno.impedimentos_json(v_id);
  v_recibo := interno.base32_aleatorio(24);

  loop
    v_tentativa := v_tentativa + 1;
    begin
      insert into public.pedido_privacidade (perfil_id, protocolo, recibo_hash, estado, confirmado_em, prazo_em,
        liberacao_prevista, impedimentos)
      values (v_id, 'PRV-' || interno.base32_aleatorio(4) || '-' || interno.base32_aleatorio(4),
        extensions.digest(v_recibo, 'sha256'), 'solicitado', pg_catalog.now(), pg_catalog.now() + v_prazo,
        (select pg_catalog.max((i ->> 'liberacao_prevista')::timestamptz) from pg_catalog.jsonb_array_elements(v_impedimentos) i),
        v_impedimentos)
      returning * into v_pedido;
      exit;
    exception when unique_violation then
      if v_tentativa >= 5 then
        raise;
      end if;
    end;
  end loop;

  update public.perfil p set status = 'exclusao_solicitada' where p.id = v_id;

  v_resposta := interno.pedido_resumo_json(v_pedido);
  -- o recibo nunca é gravado em claro, nem no resultado do comando
  perform interno.gravar_resultado_comando(p_chave, 'solicitar_exclusao', v_resposta || '{"recibo": null}'::jsonb);
  return v_resposta || pg_catalog.jsonb_build_object('recibo', v_recibo);
end;
$$;

comment on function public.solicitar_exclusao(text, text) is 'rpc:autenticado';

-- Recibo perdido (a resposta caiu depois do commit, ou o pedido veio de outra aba): emite um recibo
-- novo para o pedido ativo e invalida o antigo. Exige login recente, como o pedido. Zera o contador
-- de consultas erradas, para o titular não ficar trancado por quem tentou adivinhar.
create function public.reemitir_recibo_exclusao()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_pedido public.pedido_privacidade;
  v_recibo text;
begin
  v_id := interno.perfil_atual();
  if not interno.autenticou_ha_pouco() then
    perform interno.falhar('reautenticacao_necessaria');
  end if;
  select pp.* into v_pedido from public.pedido_privacidade pp
   where pp.perfil_id = v_id and pp.estado in ('solicitado', 'agendado')
   for update;
  if not found then
    perform interno.falhar('pedido_nao_encontrado');
  end if;
  v_recibo := interno.base32_aleatorio(24);
  update public.pedido_privacidade pp
     set recibo_hash = extensions.digest(v_recibo, 'sha256'), falhas_consulta = 0, ultima_falha_consulta_em = null
   where pp.id = v_pedido.id;
  return interno.pedido_resumo_json(v_pedido) || pg_catalog.jsonb_build_object('recibo', v_recibo);
end;
$$;

comment on function public.reemitir_recibo_exclusao() is 'rpc:autenticado';

-- Consulta pública por protocolo e recibo. Erros voltam como {"erro": ...} (sem exceção) para o
-- contador de recibos errados ser gravado: uma exceção desfaria a transação inteira da RPC.
create function public.consultar_pedido_privacidade(p_protocolo text, p_recibo text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v public.pedido_privacidade;
  v_protocolo text := pg_catalog.upper(pg_catalog.btrim(coalesce(p_protocolo, '')));
  v_falhas int;
begin
  select pp.* into v from public.pedido_privacidade pp where pp.protocolo = v_protocolo for update;
  if not found then
    return '{"erro": "pedido_nao_encontrado"}'::jsonb;
  end if;
  v_falhas := case when v.ultima_falha_consulta_em >= pg_catalog.now() - interval '1 hour' then v.falhas_consulta else 0 end;
  if v_falhas >= 5 then
    return '{"erro": "muitas_tentativas"}'::jsonb;
  end if;
  if v.recibo_hash is distinct from extensions.digest(pg_catalog.upper(pg_catalog.btrim(coalesce(p_recibo, ''))), 'sha256') then
    update public.pedido_privacidade pp
       set falhas_consulta = v_falhas + 1, ultima_falha_consulta_em = pg_catalog.now()
     where pp.id = v.id;
    return '{"erro": "pedido_nao_encontrado"}'::jsonb;
  end if;
  return pg_catalog.jsonb_build_object('protocolo', v.protocolo, 'estado', v.estado, 'confirmado_em', v.confirmado_em,
    'prazo_em', v.prazo_em, 'liberacao_prevista', v.liberacao_prevista, 'concluido_em', v.concluido_em);
end;
$$;

comment on function public.consultar_pedido_privacidade(text, text) is 'rpc:anon';

-- ler_minha_conta passa a mostrar o pedido ativo (F03.4 deixou null).
create or replace function interno.minha_conta_json(p_perfil_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'perfil_id', p.id,
    'nome', p.nome,
    'nome_curto', p.nome_curto,
    'telefone', case when u.phone is null or u.phone = '' then null
                     else '+' || pg_catalog.ltrim(u.phone, '+') end,
    'verificado_em', p.verificado_em,
    'revisao', p.revisao,
    'status', p.status,
    'aceites_pendentes', interno.aceites_pendentes(p.id),
    'ja_aceitou', exists (select 1 from public.aceite_conta a where a.perfil_id = p.id),
    'pedido_privacidade', (select interno.pedido_resumo_json(pp) from public.pedido_privacidade pp
                            where pp.perfil_id = p.id and pp.estado in ('solicitado', 'agendado')))
    from public.perfil p
    left join auth.users u on u.id = p.auth_id
   where p.id = p_perfil_id;
$$;

-- ---------------------------------------------------------------------------------------------
-- Privilégios.

revoke execute on function interno.base32_aleatorio(int), interno.impedimentos_exclusao(uuid), interno.impedimentos_json(uuid),
  interno.pedido_resumo_json(public.pedido_privacidade), interno.autenticou_ha_pouco(interval), interno.minha_conta_json(uuid)
  from public, anon, authenticated;
revoke execute on function public.consultar_impedimentos_exclusao(), public.solicitar_exclusao(text, text),
  public.reemitir_recibo_exclusao(), public.consultar_pedido_privacidade(text, text) from public, anon, authenticated;
grant execute on function public.consultar_impedimentos_exclusao(), public.solicitar_exclusao(text, text),
  public.reemitir_recibo_exclusao() to authenticated;
grant execute on function public.consultar_pedido_privacidade(text, text) to anon, authenticated;
