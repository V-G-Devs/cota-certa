-- F05.4: reservar_cotas (atômica sob a trava do bolão, idempotente), aceite dos combinados com o hash
-- JCS da versão (reconciliação, item 5) e token de verificação por cota (HMAC com chave do Vault).
-- O Passe nunca entra na checagem (D-06). Eventos sem dado pessoal: só números, quantidades e ids.

-- ---------------------------------------------------------------------------------------------
-- Peças reutilizadas por F05.5 (fila) e F05.7 (cadastro manual).

-- Bolão do convite de participação ativo (sem trava). Rascunho não existe para quem tem o código.
create function interno.bolao_do_convite(p_codigo text)
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_conv public.convite;
  v_estado text;
begin
  select c.* into v_conv from public.convite c
   where c.codigo = interno.normalizar_codigo(p_codigo) and c.finalidade = 'participacao';
  if not found then
    perform interno.falhar('convite_inexistente');
  end if;
  select b.estado into v_estado from public.bolao b where b.id = v_conv.bolao_id;
  if v_estado = 'rascunho' then
    perform interno.falhar('convite_inexistente');
  end if;
  if v_conv.revogado_em is not null or (v_conv.expira_em is not null and v_conv.expira_em <= pg_catalog.now()) then
    perform interno.falhar('convite_revogado');
  end if;
  return v_conv.bolao_id;
end;
$$;

-- Bolão aceitando reservas agora: aberto e antes do fechamento (mesmo antes do cron fechar).
create function interno.exigir_reserva_aberta(b public.bolao)
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
  if b.estado <> 'aberto' then
    perform interno.falhar('bolao_nao_aberto');
  end if;
  if pg_catalog.now() >= b.fecha_em then
    perform interno.falhar('prazo_encerrado');
  end if;
end;
$$;

-- Nome, 18+ e a versão dos combinados que a pessoa leu. Devolve a versão vigente.
create function interno.validar_entrada(p_bolao_id uuid, p_nome text, p_declarou_18 boolean, p_versao int)
returns int
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_nome text := pg_catalog.btrim(coalesce(p_nome, ''));
  v_vigente int;
begin
  if pg_catalog.char_length(v_nome) < 2 then
    perform interno.falhar('nome_obrigatorio');
  end if;
  if pg_catalog.char_length(v_nome) > 60 then
    perform interno.falhar('nome_invalido');
  end if;
  if p_declarou_18 is not true then
    perform interno.falhar('declaracao_18_obrigatoria');
  end if;
  if p_versao is null then
    perform interno.falhar('combinados_nao_aceitos');
  end if;
  select max(cv.versao) into v_vigente from public.combinado_versao cv where cv.bolao_id = p_bolao_id;
  if v_vigente is null or p_versao <> v_vigente then
    perform interno.falhar('combinados_desatualizados', coalesce(v_vigente::text, ''));
  end if;
  return v_vigente;
end;
$$;

-- Cotas que o participante tem agora (reservadas, aguardando ou pagas).
create function interno.cotas_do_participante(p_participante_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::int from public.cota c where c.titular_id = p_participante_id and c.estado <> 'livre';
$$;

-- Já pode reservar num bolão com aprovação: tem ou teve reserva, ou o pedido foi aprovado.
create function interno.entrada_liberada(p_participante_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_participante_id is not null and (
    exists (select 1 from public.reserva r where r.participante_id = p_participante_id)
    or exists (select 1 from public.fila_entrada f where f.participante_id = p_participante_id
                and f.motivo = 'aprovacao' and f.estado in ('aprovada', 'atendida')));
$$;

-- Cria (ou devolve) o participante. Participante novo acima de participantes_max → limite_participantes.
create function interno.garantir_participante(p_bolao_id uuid, p_perfil_id uuid, p_nome text, p_origem text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_nome text := pg_catalog.btrim(coalesce(p_nome, ''));
  v_max int;
begin
  if p_perfil_id is not null then
    select pa.id into v_id from public.participante pa where pa.bolao_id = p_bolao_id and pa.perfil_id = p_perfil_id;
    if v_id is not null then
      return v_id;
    end if;
  end if;
  v_max := (interno.regras_bolao(p_bolao_id) ->> 'participantes_max')::int;
  if (select count(*) from public.participante pa
       where pa.bolao_id = p_bolao_id and pa.status in ('pendente_aprovacao', 'na_fila', 'ativo')) >= v_max then
    perform interno.falhar('limite_participantes', v_max::text);
  end if;
  insert into public.participante (bolao_id, perfil_id, nome_curto, status, origem)
  values (p_bolao_id, p_perfil_id, interno.nome_curto_de(v_nome), 'ativo', p_origem)
  returning id into v_id;
  insert into public.participante_privado (participante_id, nome_completo) values (v_id, v_nome);
  return v_id;
end;
$$;

-- Grava o aceite da versão (hash conferido contra o JCS do conteúdo). Devolve {versao, aceito_em, hash_hex}.
create function interno.registrar_aceite(p_participante_id uuid, p_bolao_id uuid, p_versao int,
  p_declarou_18 boolean, p_origem text, p_ator uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_cv public.combinado_versao;
  v_aceito timestamptz;
begin
  select cv.* into v_cv from public.combinado_versao cv where cv.bolao_id = p_bolao_id and cv.versao = p_versao;
  if not found then
    perform interno.falhar('combinados_desatualizados');
  end if;
  if v_cv.hash <> interno.hash_combinados(v_cv.conteudo) then
    perform interno.falhar('combinados_hash_invalido');
  end if;
  insert into public.aceite_combinado (participante_id, versao_id, hash, declarou_18, origem)
  values (p_participante_id, v_cv.id, v_cv.hash, p_declarou_18, p_origem)
  on conflict (participante_id, versao_id) do nothing
  returning aceito_em into v_aceito;
  if v_aceito is not null then
    perform public.registrar_evento(p_bolao_id, 'combinados_aceitos', p_ator,
      pg_catalog.jsonb_build_object('versao', p_versao, 'participante_ref', p_participante_id));
  else
    select a.aceito_em into v_aceito from public.aceite_combinado a
     where a.participante_id = p_participante_id and a.versao_id = v_cv.id;
  end if;
  return pg_catalog.jsonb_build_object('versao', p_versao, 'aceito_em', v_aceito,
    'hash_hex', pg_catalog.encode(v_cv.hash, 'hex'));
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Token de verificação: HMAC-SHA256 (chave chave_token_cota_v1 do Vault) de cota|reserva|emitido_em.
-- Só o hash fica na tabela; o token é recalculado pelo servidor (bilhete, F13).

create function interno.instante_token(p_instante timestamptz)
returns text
language sql
immutable
set search_path = ''
as $$
  select pg_catalog.to_char(p_instante at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"');
$$;

create function interno.calcular_token_cota(p_cota_id uuid, p_reserva_id uuid, p_emitido_em timestamptz)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.encode(extensions.hmac(
    pg_catalog.lower(p_cota_id::text) || '|' || pg_catalog.lower(p_reserva_id::text) || '|' || interno.instante_token(p_emitido_em),
    interno.segredo_cifra('chave_token_cota_v1'), 'sha256'), 'hex');
$$;

create function interno.revogar_verificacao_cota(p_cota_id uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.verificacao_cota v set revogado_em = pg_catalog.now()
   where v.cota_id = p_cota_id and v.revogado_em is null;
$$;

create function interno.emitir_verificacao_cota(p_cota_id uuid, p_reserva_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_emitido timestamptz := pg_catalog.clock_timestamp();
begin
  perform interno.revogar_verificacao_cota(p_cota_id);
  insert into public.verificacao_cota (cota_id, reserva_id, token_hash, emitido_em)
  values (p_cota_id, p_reserva_id,
    extensions.digest(interno.calcular_token_cota(p_cota_id, p_reserva_id, v_emitido), 'sha256'), v_emitido);
end;
$$;

create function interno.token_verificacao_cota(p_cota_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select interno.calcular_token_cota(v.cota_id, v.reserva_id, v.emitido_em)
    from public.verificacao_cota v where v.cota_id = p_cota_id and v.revogado_em is null;
$$;

-- ---------------------------------------------------------------------------------------------
-- Alocação: chamada com o bolão travado. Menores números livres; a reserva vence no menor entre
-- 48 h (configuração) e o fechamento (L-08). Grava o papel participante na primeira reserva.

create function interno.alocar_reserva(p_bolao_id uuid, p_participante_id uuid, p_quantidade int, p_nota text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_reserva uuid;
  v_expira timestamptz;
  v_numeros int[];
  v_ids uuid[];
  v_perfil uuid;
  v_id uuid;
  v_nota text := nullif(pg_catalog.btrim(coalesce(p_nota, '')), '');
begin
  select x.* into b from public.bolao x where x.id = p_bolao_id;
  select array_agg(c.id order by c.numero), array_agg(c.numero order by c.numero) into v_ids, v_numeros
    from (select x.id, x.numero from public.cota x
           where x.bolao_id = p_bolao_id and x.estado = 'livre'
           order by x.numero limit p_quantidade for update) c;
  if coalesce(pg_catalog.cardinality(v_ids), 0) < p_quantidade then
    perform interno.falhar('cotas_esgotadas', coalesce(pg_catalog.cardinality(v_ids), 0)::text);
  end if;
  v_expira := least(pg_catalog.now() + (interno.regras_bolao(p_bolao_id) ->> 'reserva')::interval, b.fecha_em);
  insert into public.reserva (bolao_id, participante_id, estado, expira_em, total_ct)
  values (p_bolao_id, p_participante_id, 'ativa', v_expira, b.cota_ct * p_quantidade)
  returning id into v_reserva;
  update public.cota c
     set estado = 'reservada', reserva_id = v_reserva, titular_id = p_participante_id,
         nota_compartilhamento = pg_catalog.left(v_nota, 60)
   where c.id = any (v_ids);
  foreach v_id in array v_ids loop
    perform interno.emitir_verificacao_cota(v_id, v_reserva);
  end loop;

  update public.participante pa set status = 'ativo' where pa.id = p_participante_id and pa.status <> 'ativo';
  select pa.perfil_id into v_perfil from public.participante pa where pa.id = p_participante_id;
  if v_perfil is not null then
    insert into public.bolao_papel (bolao_id, perfil_id, papel, ativo) values (p_bolao_id, v_perfil, 'participante', true)
    on conflict (bolao_id, perfil_id, papel) do update set ativo = true;
  end if;

  return pg_catalog.jsonb_build_object('reserva_id', v_reserva, 'bolao_id', p_bolao_id,
    'numeros', pg_catalog.to_jsonb(v_numeros), 'expira_em', v_expira, 'total_ct', b.cota_ct * p_quantidade);
end;
$$;

-- Limite por pessoa e disponibilidade, na ordem do plano. p_teto_oferta: cotas seguradas por uma
-- oferta da fila para este participante (F05.5); entram na disponibilidade.
create function interno.exigir_quantidade(b public.bolao, p_participante_id uuid, p_quantidade int, p_teto_oferta int default 0)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_tem int := case when p_participante_id is null then 0 else interno.cotas_do_participante(p_participante_id) end;
  v_disp int;
begin
  if p_quantidade is null or p_quantidade < 1 then
    perform interno.falhar('quantidade_invalida');
  end if;
  if v_tem + p_quantidade > b.max_por_pessoa then
    perform interno.falhar('limite_por_pessoa', greatest(b.max_por_pessoa - v_tem, 0)::text);
  end if;
  v_disp := interno.cotas_disponiveis(b.id) + coalesce(p_teto_oferta, 0);
  if p_quantidade > v_disp then
    perform interno.falhar('cotas_esgotadas', v_disp::text);
  end if;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- RPCs.

create function public.reservar_cotas(p_codigo text, p_quantidade int, p_nome text, p_dividida_com text,
  p_declarou_18 boolean, p_versao_combinados int, p_chave_idempotencia text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  v_bolao uuid;
  b public.bolao;
  v_part uuid;
  v_status text;
  v_fila public.fila_entrada;
  v_res jsonb;
  v_chave text;
begin
  if p_chave_idempotencia is null or pg_catalog.char_length(p_chave_idempotencia) not between 1 and 120 then
    perform interno.falhar('chave_invalida');
  end if;
  v_chave := 'reservar_cotas:' || p_chave_idempotencia;
  v_bolao := interno.bolao_do_convite(p_codigo);
  b := public.travar_bolao(v_bolao);
  -- repetição (toque duplo, rede que caiu): a mesma reserva, sem nova alocação (Review Focus 4)
  if not public.executar_idempotente(v_chave, 'reservar_cotas', pg_catalog.jsonb_build_object(
       'bolao_id', v_bolao::text, 'quantidade', p_quantidade)) then
    return interno.resultado_comando(v_chave, 'reservar_cotas');
  end if;
  perform interno.exigir_reserva_aberta(b);
  perform interno.exigir_conta_apta(v_perfil);
  perform interno.exigir_sem_suspensao(v_perfil, v_bolao);
  perform interno.validar_entrada(v_bolao, p_nome, p_declarou_18, p_versao_combinados);

  select pa.id, pa.status into v_part, v_status from public.participante pa
   where pa.bolao_id = v_bolao and pa.perfil_id = v_perfil;
  if v_status = 'recusado' then
    perform interno.falhar('pedido_recusado');
  end if;
  if b.exige_aprovacao and not interno.entrada_liberada(v_part) then
    select f.* into v_fila from public.fila_entrada f
     where f.participante_id = v_part and f.motivo = 'aprovacao' order by f.entrou_em desc limit 1;
    if v_fila.estado = 'recusada' then
      perform interno.falhar('pedido_recusado');
    end if;
    perform interno.falhar('aprovacao_pendente');
  end if;
  v_part := interno.garantir_participante(v_bolao, v_perfil, p_nome, 'app');
  perform interno.exigir_quantidade(b, v_part, p_quantidade);

  perform interno.registrar_aceite(v_part, v_bolao, p_versao_combinados, true, 'app', v_perfil);
  v_res := interno.alocar_reserva(v_bolao, v_part, p_quantidade, p_dividida_com);
  -- aprovação consumida: a entrada da fila foi atendida
  update public.fila_entrada f set estado = 'atendida'
   where f.participante_id = v_part and f.motivo = 'aprovacao' and f.estado = 'aprovada';

  perform public.registrar_evento(v_bolao, 'cotas_reservadas', v_perfil, pg_catalog.jsonb_build_object(
    'reserva_id', v_res ->> 'reserva_id', 'quantidade', p_quantidade, 'numeros', v_res -> 'numeros',
    'expira_em', interno.instante_utc((v_res ->> 'expira_em')::timestamptz)));
  perform interno.gravar_resultado_comando(v_chave, 'reservar_cotas', v_res);
  return v_res;
end;
$$;

comment on function public.reservar_cotas(text, int, text, text, boolean, int, text) is 'rpc:autenticado';

-- Reaceite depois de versionar_combinados (D-14.4). Só quem já participa do bolão.
create function public.aceitar_combinados(p_bolao_id uuid, p_versao int, p_declarou_18 boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid := interno.perfil_atual();
  b public.bolao;
  v_part uuid;
  v_vigente int;
begin
  b := public.travar_bolao(p_bolao_id);
  select pa.id into v_part from public.participante pa where pa.bolao_id = p_bolao_id and pa.perfil_id = v_perfil;
  if v_part is null then
    perform interno.falhar('sem_permissao');
  end if;
  if p_declarou_18 is not true then
    perform interno.falhar('declaracao_18_obrigatoria');
  end if;
  select max(cv.versao) into v_vigente from public.combinado_versao cv where cv.bolao_id = p_bolao_id;
  if p_versao is null or p_versao <> v_vigente then
    perform interno.falhar('combinados_desatualizados', coalesce(v_vigente::text, ''));
  end if;
  return interno.registrar_aceite(v_part, p_bolao_id, p_versao, true, 'app', v_perfil);
end;
$$;

comment on function public.aceitar_combinados(uuid, int, boolean) is 'rpc:autenticado';

revoke execute on function interno.bolao_do_convite(text), interno.exigir_reserva_aberta(public.bolao),
  interno.validar_entrada(uuid, text, boolean, int), interno.cotas_do_participante(uuid),
  interno.entrada_liberada(uuid), interno.garantir_participante(uuid, uuid, text, text),
  interno.registrar_aceite(uuid, uuid, int, boolean, text, uuid), interno.instante_token(timestamptz),
  interno.calcular_token_cota(uuid, uuid, timestamptz), interno.revogar_verificacao_cota(uuid),
  interno.emitir_verificacao_cota(uuid, uuid), interno.token_verificacao_cota(uuid),
  interno.alocar_reserva(uuid, uuid, int, text), interno.exigir_quantidade(public.bolao, uuid, int, int)
  from public, anon, authenticated;
grant execute on function interno.token_verificacao_cota(uuid), interno.revogar_verificacao_cota(uuid) to service_role;
revoke execute on function public.reservar_cotas(text, int, text, text, boolean, int, text),
  public.aceitar_combinados(uuid, int, boolean) from public, anon, authenticated;
grant execute on function public.reservar_cotas(text, int, text, text, boolean, int, text),
  public.aceitar_combinados(uuid, int, boolean) to authenticated;
