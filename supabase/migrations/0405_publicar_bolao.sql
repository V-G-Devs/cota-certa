-- F04.5: publicar_bolao — congela a configuração (D-13.10), sorteia a semente e publica o compromisso
-- (D-13.12), grava os combinados versão 1 (hash = SHA-256 do JCS, reconciliação item 5; D-13.26) e
-- torna vigente a chave Pix versão 1. Idempotente pela chave do comando (Review Focus 4).

-- Compromisso `semente-v1` igual ao compromissoSemente da F01 (vetores/semente.json):
-- sha256(JCS(["semente-v1", bolao_id minúsculo, semente em hex minúsculo])).
create function interno.compromisso_semente(p_bolao_id uuid, p_semente bytea)
returns bytea
language sql
immutable
security definer
set search_path = ''
as $$
  select extensions.digest(pg_catalog.convert_to(interno.jcs(pg_catalog.jsonb_build_array(
    'semente-v1', pg_catalog.lower(p_bolao_id::text), pg_catalog.encode(p_semente, 'hex'))), 'UTF8'), 'sha256');
$$;

-- Instante canônico dos combinados: texto UTC com segundos.
create function interno.instante_utc(p_instante timestamptz)
returns text
language sql
immutable
set search_path = ''
as $$
  select pg_catalog.to_char(p_instante at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"');
$$;

-- Conteúdo `combinados-v1` do estado atual do bolão. Só strings, inteiros e booleanos (interno.jcs).
create function interno.conteudo_combinados(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_fuso text;
  v_horas numeric;
begin
  select x.* into b from public.bolao x where x.id = p_bolao_id;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;
  select c.fuso into v_fuso from public.concurso c where c.id = b.concurso_id;
  v_horas := pg_catalog.round(extract(epoch from (b.conciliacao_ate - b.fecha_em)) / 3600, 1);
  return pg_catalog.jsonb_build_object(
    'v', 'combinados-v1',
    'itens', pg_catalog.jsonb_build_array(
      'O prêmio é dividido por cota paga.',
      'Prêmio pequeno também é dividido.',
      'Centavos pelo maior resto, desempate pelo número da cota.',
      'Desistência com devolução até o fechamento. Depois do fechamento não há devolução; o organizador pode transferir a cota até o sorteio.',
      'Só entra no jogo a cota com pagamento confirmado até '
        || pg_catalog.rtrim(pg_catalog.rtrim(v_horas::text, '0'), '.') || ' h depois do fechamento.',
      'O app monta os jogos no fechamento. Se o organizador não selar até '
        || pg_catalog.to_char(b.selo_limite_em at time zone coalesce(v_fuso, 'America/Sao_Paulo'), 'DD/MM HH24:MI')
        || ', o app sela sozinho.',
      'O prêmio vale só para os jogos registrados. Jogo não registrado gera devolução proporcional.',
      'As regras travam no primeiro pagamento confirmado.',
      'O organizador não cobra taxa.',
      'O Cota Certa não recebe dinheiro nem registra apostas. O pagamento é direto ao organizador.'),
    'parametros', pg_catalog.jsonb_build_object(
      'cota_ct', b.cota_ct, 'total_cotas', b.total_cotas, 'max_por_pessoa', b.max_por_pessoa,
      'fecha_em', interno.instante_utc(b.fecha_em), 'conciliacao_ate', interno.instante_utc(b.conciliacao_ate),
      'selo_limite_em', interno.instante_utc(b.selo_limite_em), 'modo_numeros', b.modo_numeros,
      'formato', b.formato, 'tipo', b.tipo, 'modo_pix', b.modo_pix));
end;
$$;

create function interno.hash_combinados(p_conteudo jsonb)
returns bytea
language sql
immutable
security definer
set search_path = ''
as $$
  select extensions.digest(pg_catalog.convert_to(interno.jcs(p_conteudo), 'UTF8'), 'sha256');
$$;

create function public.publicar_bolao(p_bolao_id uuid, p_chave_idempotencia text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.bolao;
  v_perfil uuid;
  v_cfg public.config_loteria;
  v_regras jsonb;
  v_semente bytea;
  v_compromisso bytea;
  v_conteudo jsonb;
  v_hash bytea;
  v_codigo text;
  v_resultado jsonb;
begin
  b := public.travar_bolao(p_bolao_id);
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  v_perfil := interno.perfil_atual();
  if p_chave_idempotencia is null or pg_catalog.char_length(p_chave_idempotencia) not between 8 and 200 then
    perform interno.falhar('chave_invalida');
  end if;
  -- repetição (duplo toque, rede que caiu): mesma resposta, sem nova semente nem evento
  if not public.executar_idempotente(p_chave_idempotencia, 'publicar_bolao',
       pg_catalog.jsonb_build_object('bolao_id', p_bolao_id::text)) then
    return interno.resultado_comando(p_chave_idempotencia, 'publicar_bolao');
  end if;
  if b.estado <> 'rascunho' then
    perform interno.falhar('estado_invalido');
  end if;
  perform interno.exigir_conta_apta(v_perfil);
  perform interno.exigir_sem_suspensao(v_perfil, p_bolao_id);

  -- congela a versão vigente e revalida tudo contra ela (D-13.10, D-13.20)
  v_cfg := public.config_vigente(p_bolao_id);
  v_regras := interno.regras_bolao(p_bolao_id);
  perform interno.validar_cotas(b.cota_ct, b.total_cotas, b.max_por_pessoa, v_regras);
  perform interno.validar_prazos(b.fecha_em, v_regras);
  if b.modo_pix = 'automatico' and not interno.recurso_ligado(p_bolao_id, 'abacatepay_beta') then
    perform interno.falhar('modo_pix_indisponivel');
  end if;
  if not exists (select 1 from public.chave_pix_historico k where k.bolao_id = p_bolao_id and k.versao = 1) then
    perform interno.falhar('chave_pix_ausente');
  end if;

  v_semente := extensions.gen_random_bytes(32);
  v_compromisso := interno.compromisso_semente(p_bolao_id, v_semente);
  update public.bolao
     set estado = 'aberto',
         config_versao_id = v_cfg.id,
         conciliacao_ate = b.fecha_em + (v_regras ->> 'conciliacao')::interval,
         selo_limite_em = b.fecha_em + (v_regras ->> 'selo')::interval,
         semente_cifrada = interno.cifrar(pg_catalog.encode(v_semente, 'hex')),
         compromisso_semente = v_compromisso
   where id = p_bolao_id;

  v_conteudo := interno.conteudo_combinados(p_bolao_id);
  v_hash := interno.hash_combinados(v_conteudo);
  insert into public.combinado_versao (bolao_id, versao, conteudo, hash, publicado_em)
  values (p_bolao_id, 1, v_conteudo, v_hash, pg_catalog.now());

  update public.chave_pix_historico
     set vigente_desde = pg_catalog.now(), motivo = 'publicacao'
   where bolao_id = p_bolao_id and versao = 1;

  perform public.registrar_evento(p_bolao_id, 'bolao_publicado', v_perfil, pg_catalog.jsonb_build_object(
    'config_versao', v_cfg.versao, 'combinados_versao', 1, 'combinados_hash', pg_catalog.encode(v_hash, 'hex'),
    'chave_versao', 1, 'formato', b.formato, 'cota_ct', b.cota_ct, 'total_cotas', b.total_cotas));
  perform public.registrar_evento(p_bolao_id, 'semente_comprometida', v_perfil, pg_catalog.jsonb_build_object(
    'compromisso', pg_catalog.encode(v_compromisso, 'hex'), 'versao', 'semente-v1'));

  perform interno.apos_publicar(p_bolao_id);

  select c.codigo into v_codigo from public.convite c
   where c.bolao_id = p_bolao_id and c.finalidade = 'participacao' and c.revogado_em is null
   order by c.criado_em desc limit 1;
  v_resultado := pg_catalog.jsonb_build_object(
    'estado', 'aberto', 'codigo', v_codigo, 'compromisso_hex', pg_catalog.encode(v_compromisso, 'hex'),
    'config_versao', v_cfg.versao, 'combinados_versao', 1, 'combinados_hash_hex', pg_catalog.encode(v_hash, 'hex'));
  perform interno.gravar_resultado_comando(p_chave_idempotencia, 'publicar_bolao', v_resultado);
  return v_resultado;
end;
$$;

comment on function public.publicar_bolao(uuid, text) is 'rpc:autenticado';

revoke execute on function interno.compromisso_semente(uuid, bytea), interno.instante_utc(timestamptz),
  interno.conteudo_combinados(uuid), interno.hash_combinados(jsonb)
  from public, anon, authenticated;
grant execute on function interno.compromisso_semente(uuid, bytea), interno.conteudo_combinados(uuid),
  interno.hash_combinados(jsonb) to service_role;
revoke execute on function public.publicar_bolao(uuid, text) from public, anon, authenticated;
grant execute on function public.publicar_bolao(uuid, text) to authenticated;
-- JCS puro: a Edge/serviço confere hashes (combinados, selo) com a mesma função do banco.
grant execute on function interno.jcs(jsonb) to service_role;

-- O B05 mostra os combinados vindos do servidor (nunca reescritos no app): ler_rascunho passa a
-- trazer o conteúdo combinados-v1 que a publicação vai gravar.
create or replace function public.ler_rascunho(p_bolao_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  return interno.projetar_rascunho(p_bolao_id)
    || pg_catalog.jsonb_build_object('combinados', interno.conteudo_combinados(p_bolao_id));
end;
$$;
