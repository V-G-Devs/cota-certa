-- Aplicações e revogações são fatos separados para preservar o histórico da moderação.
create table public.suspensao (
  id uuid primary key default gen_random_uuid(),
  ocorrencia_id uuid not null references public.ocorrencia(id),
  alvo_tipo text not null check (alvo_tipo in ('bolao', 'organizador')),
  alvo_id uuid not null,
  acoes_bloqueadas text[] not null check (cardinality(acoes_bloqueadas) > 0),
  motivo text not null,
  autor_id uuid not null,
  vigente_desde timestamptz not null,
  vigente_ate timestamptz check (vigente_ate > vigente_desde)
);
create index suspensao_alvo_idx on public.suspensao (alvo_tipo, alvo_id, vigente_desde desc);

create table public.suspensao_revogacao (
  suspensao_id uuid primary key references public.suspensao(id),
  ocorrencia_id uuid not null references public.ocorrencia(id),
  revogada_em timestamptz not null,
  revogada_por uuid not null,
  motivo_revogacao text not null
);

alter table public.suspensao enable row level security;
alter table public.suspensao_revogacao enable row level security;
revoke all on public.suspensao, public.suspensao_revogacao from public, anon, authenticated, service_role, cota_equipe;

create trigger suspensao_imutavel before update or delete or truncate on public.suspensao
  for each statement execute function interno.auditoria_imutavel();
create trigger suspensao_revogacao_imutavel before update or delete or truncate on public.suspensao_revogacao
  for each statement execute function interno.auditoria_imutavel();

insert into public.modelo_aviso (tipo, titulo, corpo, link)
values
  ('suspensao_aplicada', 'Suspensão aplicada',
   'A equipe do Cota Certa pausou as ações indicadas para você. Para pedir revisão, responda pelo protocolo {protocolo}.', '/avisos'),
  ('suspensao_revogada', 'Suspensão revogada',
   'A equipe do Cota Certa liberou as ações pausadas. Para falar com a equipe, responda pelo protocolo {protocolo}.', '/avisos');

create function interno.suspensao_vigente(p_alvo_tipo text, p_alvo_id uuid, p_agora timestamptz)
returns setof public.suspensao
language sql
stable
security definer
set search_path = ''
as $$
  select s.* from public.suspensao s
   where s.alvo_tipo = p_alvo_tipo and s.alvo_id = p_alvo_id
     and s.vigente_desde <= p_agora and (s.vigente_ate is null or p_agora < s.vigente_ate)
     and not exists (
       select 1 from public.suspensao_revogacao r
        where r.suspensao_id = s.id and r.revogada_em <= p_agora
     );
$$;

create function public.suspensao_ativa(
  p_alvo_tipo text, p_alvo_id uuid, p_acao text, p_agora timestamptz default null
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from interno.suspensao_vigente(p_alvo_tipo, p_alvo_id, coalesce(p_agora, interno.agora())) s
     where p_acao = any (s.acoes_bloqueadas)
  );
$$;

create function public.decidir_suspensao(
  p_protocolo text, p_alvo_tipo text, p_alvo_id uuid, p_decisao text,
  p_acoes_bloqueadas text[], p_motivo text, p_vigente_ate timestamptz default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_operador uuid := public.operador_sql('moderacao');
  v_agora timestamptz := interno.agora();
  v_motivo text := nullif(pg_catalog.btrim(p_motivo), '');
  v_ocorrencia public.ocorrencia;
  v_bolao public.bolao;
  v_destinatario uuid;
  v_bolao_id uuid;
  v_acoes text[];
  v_validas text[];
  v_suspensao public.suspensao;
  v_tipo text;
begin
  if v_motivo is null then
    perform interno.falhar('motivo_obrigatorio');
  end if;
  if p_alvo_tipo is null or p_alvo_tipo not in ('bolao', 'organizador') or p_alvo_id is null then
    perform interno.falhar('alvo_invalido');
  end if;
  if p_decisao is null or p_decisao not in ('aplicar','revogar') then
    perform interno.falhar('decisao_invalida');
  end if;

  select o.* into v_ocorrencia from public.ocorrencia o where o.protocolo = p_protocolo;
  if not found or v_ocorrencia.bolao_id is null then
    perform interno.falhar('protocolo_inexistente');
  end if;
  v_bolao := public.travar_bolao(v_ocorrencia.bolao_id);
  perform interno.exigir_sem_conflito(v_operador, v_bolao.id);
  v_destinatario := v_bolao.organizador_id;
  if (p_alvo_tipo = 'bolao' and p_alvo_id <> v_bolao.id)
     or (p_alvo_tipo = 'organizador' and p_alvo_id <> v_destinatario) then
    perform interno.falhar('protocolo_inexistente');
  end if;

  if p_alvo_tipo = 'bolao' then
    v_bolao_id := v_bolao.id;
    v_validas := array['convite', 'reserva', 'publicar_convite'];
    v_acoes := coalesce(p_acoes_bloqueadas, array['convite', 'reserva']);
  else
    v_validas := array['criar_bolao', 'publicar_bolao'];
    v_acoes := coalesce(p_acoes_bloqueadas, v_validas);
  end if;

  if p_decisao = 'aplicar' then
    if v_acoes && array['conciliar', 'finalizar_conciliacao', 'selar', 'registrar_devolucao',
                        'concluir_registro', 'declarar_repasse', 'confirmar_recebimento', 'leitura'] then
      perform interno.falhar('acao_protegida');
    end if;
    if pg_catalog.cardinality(v_acoes) = 0 or not v_acoes <@ v_validas then
      perform interno.falhar('acao_invalida');
    end if;
    if p_vigente_ate <= v_agora then
      perform interno.falhar('vigencia_invalida');
    end if;
    v_acoes := array(select distinct a from pg_catalog.unnest(v_acoes) a order by a);
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('suspensao:' || p_alvo_tipo || ':' || p_alvo_id::text));
  select s.* into v_suspensao from interno.suspensao_vigente(p_alvo_tipo, p_alvo_id, v_agora) s;
  if p_decisao = 'aplicar' then
    if v_suspensao.id is not null then
      perform interno.falhar('ja_suspenso');
    end if;
    insert into public.suspensao (ocorrencia_id, alvo_tipo, alvo_id, acoes_bloqueadas, motivo, autor_id, vigente_desde, vigente_ate)
    values (v_ocorrencia.id, p_alvo_tipo, p_alvo_id, v_acoes, v_motivo, v_operador, v_agora, p_vigente_ate)
    returning * into v_suspensao;
    v_tipo := 'suspensao_aplicada';
  else
    if v_suspensao.id is null then
      perform interno.falhar('nao_suspenso');
    end if;
    insert into public.suspensao_revogacao (suspensao_id, ocorrencia_id, revogada_em, revogada_por, motivo_revogacao)
    values (v_suspensao.id, v_ocorrencia.id, v_agora, v_operador, v_motivo);
    v_tipo := 'suspensao_revogada';
  end if;

  if v_bolao_id is not null then
    perform public.registrar_evento(v_bolao_id, v_tipo, null,
      pg_catalog.jsonb_build_object('acoes', v_suspensao.acoes_bloqueadas));
  end if;
  -- A motivação fica na decisão restrita. A trilha vincula sua versão sem copiar texto livre.
  perform interno.registrar_auditoria_equipe(v_operador, 'moderacao', v_tipo, p_alvo_tipo, v_suspensao.id,
    pg_catalog.encode(extensions.digest(v_motivo, 'sha256'), 'hex'), 'ok');
  perform interno.enfileirar_aviso(v_destinatario, v_tipo, v_bolao_id, 'suspensao:' || v_suspensao.id::text,
    pg_catalog.jsonb_build_object('protocolo', p_protocolo));
  return v_suspensao.id;
end;
$$;

revoke execute on function interno.suspensao_vigente(text, uuid, timestamptz),
  public.suspensao_ativa(text, uuid, text, timestamptz),
  public.decidir_suspensao(text, text, uuid, text, text[], text, timestamptz)
  from public, anon, authenticated, service_role, cota_equipe;
grant execute on function public.suspensao_ativa(text, uuid, text, timestamptz),
  public.decidir_suspensao(text, text, uuid, text, text[], text, timestamptz) to cota_equipe;
