-- F03.3: documentos legais versionados, aceite da conta com declaração 18+ e conta apta
-- (D-14.1, L-62 a L-65; D-14.3; D-14.5 textos provisórios).

create table public.documento_legal (
  id uuid primary key default gen_random_uuid(),
  tipo text not null check (tipo in ('termos_uso', 'politica_privacidade')),
  versao int not null check (versao > 0),
  titulo text not null,
  conteudo text not null,                 -- Markdown
  hash bytea not null,                    -- sha256(conteudo)
  obrigatorio boolean not null default true,
  publicado_em timestamptz not null,
  unique (tipo, versao)
);

comment on table public.documento_legal is 'Termos e política versionados. Vigente = maior versão por tipo já publicada. Imutável: versão nova é linha nova.';

create table public.aceite_conta (
  id uuid primary key default gen_random_uuid(),
  perfil_id uuid not null references public.perfil(id) on delete restrict,
  documento_id uuid not null references public.documento_legal(id) on delete restrict,
  declarou_18 boolean not null,
  aceito_em timestamptz not null default now(),
  origem text not null check (origem in ('web', 'app')),
  hash_documento bytea not null,
  unique (perfil_id, documento_id)
);

comment on table public.aceite_conta is 'Prova do aceite (append-only). Retida na exclusão da conta (04, fluxo 2).';

-- ---------------------------------------------------------------------------------------------
-- Imutabilidade e integridade.

create function interno.documento_legal_guarda()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.hash is distinct from extensions.digest(new.conteudo, 'sha256') then
      perform interno.falhar('documento_hash_invalido');
    end if;
    return new;
  end if;
  perform interno.falhar('documento_imutavel', tg_op);
  return null;
end;
$$;

create trigger documento_imutavel
  before insert or update or delete on public.documento_legal
  for each row execute function interno.documento_legal_guarda();

create function interno.aceite_imutavel()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform interno.falhar('aceite_imutavel', tg_op);
  return null;
end;
$$;

create trigger aceite_imutavel
  before update or delete on public.aceite_conta
  for each row execute function interno.aceite_imutavel();

create trigger aceite_sem_truncate
  before truncate on public.aceite_conta
  for each statement execute function interno.aceite_imutavel();

-- ---------------------------------------------------------------------------------------------
-- RLS. anon lê os documentos só pela RPC ler_documentos_vigentes (a varredura F02 mantém anon
-- lendo só config_loteria e concurso).

alter table public.documento_legal enable row level security;
alter table public.aceite_conta enable row level security;

revoke all on public.documento_legal from public, anon, authenticated;
revoke all on public.aceite_conta from public, anon, authenticated;
grant select on public.documento_legal to authenticated;
grant select on public.aceite_conta to authenticated;

create policy documento_publicado on public.documento_legal
  for select to authenticated
  using (publicado_em <= now());

create policy aceite_proprio on public.aceite_conta
  for select to authenticated
  using (perfil_id = (select p.id from public.perfil p where p.auth_id = auth.uid()));

-- ---------------------------------------------------------------------------------------------
-- Seed v1 (texto provisório, D-14.5: revisão do advogado antes do lançamento; a versão revisada
-- entra como versão 2 por migração e pede novo aceite a todos).

insert into public.documento_legal (tipo, versao, titulo, conteudo, hash, publicado_em)
select t.tipo, 1, t.titulo, t.conteudo, extensions.digest(t.conteudo, 'sha256'), '2026-12-01 00:00:00-03'
  from (values
  ('termos_uso', 'Termos de uso', $termos$# Termos de uso do Cota Certa

Versão 1 (provisória).

## O que o Cota Certa faz
O Cota Certa ajuda um grupo de amigos a organizar um bolão da Mega da Virada: quem participa, quantas cotas cada um tem, quais jogos foram feitos e quanto cada um recebe se o bolão ganhar.

## O que o Cota Certa não faz
- O Cota Certa não recebe, não guarda e não movimenta o dinheiro do bolão. O pagamento das cotas e dos prêmios é feito por Pix diretamente entre as pessoas.
- O Cota Certa não registra apostas na Caixa e não paga prêmios. Quem registra os jogos na lotérica e recebe o prêmio é o organizador.

## Quem pode usar
O uso é só para maiores de 18 anos. Ao aceitar estes termos você declara ter 18 anos ou mais.

## Sua conta
Seu número de celular é a sua identidade no Cota Certa. Você entra com um código enviado por SMS e continua conectado neste aparelho até sair.

## Responsabilidades
O organizador responde pelo bolão que cria: cobrar, registrar os jogos, guardar os bilhetes e repassar os prêmios. Cada participante confere o próprio pagamento e a lista selada.

## Excluir a conta
Você pode pedir a exclusão da conta a qualquer momento pela página /privacidade/excluir-conta. O pedido nunca é recusado; se você ainda tiver obrigação em um bolão em andamento, a exclusão é feita quando ele terminar.
$termos$),
  ('politica_privacidade', 'Política de privacidade', $politica$# Política de privacidade do Cota Certa

Versão 1 (provisória).

## Dados que usamos
- Telefone celular: é a sua identidade e serve para entrar.
- Nome e nome curto: aparecem para as pessoas dos bolões de que você participa.
- Participação nos bolões: cotas, pagamentos informados e prêmios.

## Quem vê o quê
- O organizador é o controlador dos dados do bolão que cria. Ele vê o seu telefone completo, porque precisa cobrar, devolver e pagar o prêmio.
- O co-organizador não vê o seu telefone.
- Os outros participantes veem só o seu nome curto e a contagem de quem pagou. Nunca o seu telefone.

## Histórico do bolão
O histórico do bolão (jogos selados, pagamentos confirmados e prêmios) é preservado para que todos possam conferir. Quando você exclui a conta, sua identidade é removida desse histórico e aparece como "Participante removido".

## Seus direitos
- Excluir a conta: pela página /privacidade/excluir-conta, com protocolo, em até 30 dias.
- Exportar os seus dados ou trocar o telefone: peça pelo suporte.

Dados que o organizador copiou fora do app, como no WhatsApp ou no extrato do banco, não são alcançados pela exclusão.
$politica$)
  ) as t(tipo, titulo, conteudo);

-- ---------------------------------------------------------------------------------------------
-- Funções.

-- Documentos obrigatórios vigentes agora.
create function interno.documentos_vigentes()
returns setof public.documento_legal
language sql
stable
security definer
set search_path = ''
as $$
  select distinct on (d.tipo) d.*
    from public.documento_legal d
   where d.publicado_em <= pg_catalog.now()
   order by d.tipo, d.versao desc;
$$;

-- Falta aceite (com 18+) de algum documento obrigatório vigente.
create function interno.aceites_pendentes(p_perfil_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from interno.documentos_vigentes() d
     where d.obrigatorio
       and not exists (select 1 from public.aceite_conta a
                        where a.perfil_id = p_perfil_id and a.documento_id = d.id and a.declarou_18));
$$;

create function interno.conta_apta(p_perfil_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select p.verificado_em is not null and p.status = 'ativo' and not interno.aceites_pendentes(p.id)
      from public.perfil p where p.id = p_perfil_id), false);
$$;

-- Mesma regra de conta_apta, com o código do primeiro motivo (04, fluxo 1, passo 5).
create function interno.exigir_conta_apta(p_perfil_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v public.perfil;
begin
  select p.* into v from public.perfil p where p.id = p_perfil_id for share;
  if not found then
    perform interno.falhar('perfil_inexistente');
  end if;
  if v.verificado_em is null then
    perform interno.falhar('telefone_nao_verificado');
  end if;
  if v.status <> 'ativo' then
    perform interno.falhar('conta_em_exclusao');
  end if;
  if interno.aceites_pendentes(v.id) then
    perform interno.falhar('aceite_pendente');
  end if;
end;
$$;

create function public.ler_documentos_vigentes()
returns table (tipo text, versao int, titulo text, conteudo text, hash_hex text, aceito boolean, aceito_em timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select d.tipo, d.versao, d.titulo, d.conteudo, pg_catalog.encode(d.hash, 'hex'),
         a.aceito_em is not null, a.aceito_em
    from interno.documentos_vigentes() d
    left join lateral (
      select x.aceito_em from public.aceite_conta x
        join public.perfil p on p.id = x.perfil_id
       where x.documento_id = d.id and x.declarou_18
         and auth.uid() is not null and p.auth_id = auth.uid()
       limit 1) a on true
   order by d.tipo;
$$;

comment on function public.ler_documentos_vigentes() is 'rpc:anon';

create function public.registrar_aceites_conta(p_versoes jsonb, p_declarou_18 boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_perfil public.perfil;
  d public.documento_legal;
begin
  v_id := interno.perfil_atual();
  select p.* into v_perfil from public.perfil p where p.id = v_id for update;
  if v_perfil.verificado_em is null then
    perform interno.falhar('telefone_nao_verificado');
  end if;
  if v_perfil.status <> 'ativo' then
    perform interno.falhar('conta_em_exclusao');
  end if;
  if p_declarou_18 is not true then
    perform interno.falhar('maioridade_nao_declarada');
  end if;
  if p_versoes is null or pg_catalog.jsonb_typeof(p_versoes) <> 'object'
     or exists (select 1 from interno.documentos_vigentes() x where x.obrigatorio and not (p_versoes ? x.tipo)) then
    perform interno.falhar('aceite_incompleto');
  end if;
  if exists (select 1 from interno.documentos_vigentes() x
              where x.obrigatorio and (p_versoes ->> x.tipo) is distinct from x.versao::text) then
    perform interno.falhar('versao_desatualizada');
  end if;

  for d in select * from interno.documentos_vigentes() x where x.obrigatorio loop
    insert into public.aceite_conta (perfil_id, documento_id, declarou_18, origem, hash_documento)
    values (v_perfil.id, d.id, true, 'web', d.hash)
    on conflict (perfil_id, documento_id) do nothing;
  end loop;

  return pg_catalog.jsonb_build_object('aceites', coalesce((
    select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('tipo', x.tipo, 'versao', x.versao, 'aceito_em', a.aceito_em)
                                order by x.tipo)
      from interno.documentos_vigentes() x
      join public.aceite_conta a on a.documento_id = x.id and a.perfil_id = v_perfil.id
     where x.obrigatorio), '[]'::jsonb));
end;
$$;

comment on function public.registrar_aceites_conta(jsonb, boolean) is 'rpc:autenticado';

-- ---------------------------------------------------------------------------------------------
-- Privilégios.

revoke execute on function interno.documento_legal_guarda(), interno.aceite_imutavel(), interno.documentos_vigentes(),
  interno.aceites_pendentes(uuid), interno.conta_apta(uuid), interno.exigir_conta_apta(uuid)
  from public, anon, authenticated;
revoke execute on function public.ler_documentos_vigentes(), public.registrar_aceites_conta(jsonb, boolean)
  from public, anon, authenticated;
grant execute on function public.ler_documentos_vigentes() to anon, authenticated;
grant execute on function public.registrar_aceites_conta(jsonb, boolean) to authenticated;
