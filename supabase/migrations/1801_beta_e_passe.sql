-- F16.1 (PGX-212): beta fechado do AbacatePay e modelo do Passe desligado (D-07, D-08).
-- Numeração 18xx: a F16 entra depois do lançamento, e as migrações 1700/1701 (F17) já estão aplicadas;
-- um número 16xx ficaria fora de ordem no `supabase db push`.
-- Interruptor global: config_loteria.flags.abacatepay_beta (F02), ligado só por
-- propor_configuracao + publicar_configuracao (D-13.17). Aqui só a lista de organizadores convidados.

create table public.beta_abacatepay (
  perfil_id uuid primary key references public.perfil(id),
  habilitado_por uuid not null references public.perfil(id),
  habilitado_em timestamptz not null default now(),
  revogado_em timestamptz null,
  motivo text not null check (char_length(btrim(motivo)) between 1 and 500)
);
alter table public.beta_abacatepay enable row level security;
revoke all on public.beta_abacatepay from public, anon, authenticated, service_role, cota_equipe;

-- Passe (D-06, D-08): só o modelo de dados. Nenhuma RPC de escrita nesta fase.
create table public.plano (
  id uuid primary key default gen_random_uuid(),
  codigo text not null check (codigo ~ '^[a-z0-9][a-z0-9-]*$'),
  versao int not null check (versao > 0),
  teto_participantes int null check (teto_participantes > 0),
  preco_ct bigint not null check (preco_ct >= 0),
  requer_verificado boolean not null default false,
  vigencia tstzrange not null,
  unique (codigo, versao)
);

create table public.compra (
  id uuid primary key default gen_random_uuid(),
  bolao_id uuid not null references public.bolao(id),
  organizador_id uuid not null references public.perfil(id),
  plano_id uuid not null references public.plano(id),
  canal text not null check (canal in ('pix_app', 'loja_android', 'loja_ios')),
  valor_ct bigint not null check (valor_ct >= 0),
  referencia_externa text null,
  estado text not null default 'iniciada' check (estado in
    ('iniciada', 'pendente', 'aprovada', 'recusada', 'cancelada', 'expirada', 'estornada', 'pendente_organizador')),
  criada_em timestamptz not null default now(),
  confirmada_em timestamptz null,
  unique (canal, referencia_externa)
);
create index compra_bolao_estado_idx on public.compra (bolao_id, estado);

alter table public.plano enable row level security;
alter table public.compra enable row level security;
revoke all on public.plano, public.compra from public, anon, authenticated, service_role, cota_equipe;

-- Valores ilustrativos enquanto flags.passe_ligado = false (D-08).
insert into public.plano (codigo, versao, teto_participantes, preco_ct, requer_verificado, vigencia)
values ('passe-2026', 1, 3, 990, false, tstzrange('2026-12-01 00:00-03', null));

-- Habilita ou revoga um organizador no beta. Só a equipe de configuração, pelo SQL com o próprio login.
create function interno.habilitar_beta_abacatepay(p_perfil_id uuid, p_habilitar boolean, p_motivo text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_operador uuid := public.operador_sql('configuracao');
  v_motivo text := pg_catalog.btrim(coalesce(p_motivo, ''));
begin
  if v_motivo = '' then
    perform interno.falhar('motivo_obrigatorio');
  end if;
  if p_habilitar is null then
    perform interno.falhar('decisao_invalida');
  end if;
  if not exists (select 1 from public.perfil p where p.id = p_perfil_id) then
    perform interno.falhar('perfil_inexistente');
  end if;
  if p_habilitar then
    insert into public.beta_abacatepay (perfil_id, habilitado_por, habilitado_em, revogado_em, motivo)
    values (p_perfil_id, v_operador, pg_catalog.now(), null, v_motivo)
    on conflict (perfil_id) do update
      set habilitado_por = excluded.habilitado_por, habilitado_em = excluded.habilitado_em,
          revogado_em = null, motivo = excluded.motivo;
  else
    update public.beta_abacatepay b set revogado_em = pg_catalog.now(), motivo = v_motivo
     where b.perfil_id = p_perfil_id and b.revogado_em is null;
  end if;
  perform interno.registrar_auditoria_equipe(v_operador, 'configuracao', 'beta_abacatepay_alterado',
    case when p_habilitar then 'habilitar' else 'revogar' end, p_perfil_id, v_motivo, 'ok');
end;
$$;

-- Interruptor global ligado e perfil habilitado e não revogado.
create function public.no_beta_abacatepay(p_perfil_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select interno.recurso_ligado(null, 'abacatepay_beta')
     and exists (select 1 from public.beta_abacatepay b where b.perfil_id = p_perfil_id and b.revogado_em is null);
$$;

revoke execute on function interno.habilitar_beta_abacatepay(uuid, boolean, text)
  from public, anon, authenticated, service_role;
grant execute on function interno.habilitar_beta_abacatepay(uuid, boolean, text) to cota_equipe;
-- Edges (service_role) consultam; o cliente usa meus_recursos (F16.10), sem consultar terceiros.
revoke execute on function public.no_beta_abacatepay(uuid) from public, anon, authenticated;
grant execute on function public.no_beta_abacatepay(uuid) to service_role;
