-- F04.3: editar_rascunho com chave Pix versão 1 (cifrada) e validações de horário (D-13.2, D-13.3,
-- D-13.20). Horários sempre comparados como timestamptz: a configuração traz os limites com fuso
-- explícito, então o fuso da sessão não muda nada (Review Focus 1).

-- ---------------------------------------------------------------------------------------------
-- Chave Pix: normalização (reconciliação, item 33) e máscara.

create function interno.cpf_valido(p_cpf text)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  v int[];
  s int;
  d1 int;
  d2 int;
begin
  if p_cpf !~ '^\d{11}$' or p_cpf ~ '^(\d)\1{10}$' then
    return false;
  end if;
  v := array(select pg_catalog.substr(p_cpf, i, 1)::int from pg_catalog.generate_series(1, 11) i);
  s := 0;
  for i in 1..9 loop s := s + v[i] * (11 - i); end loop;
  d1 := (s * 10) % 11; if d1 = 10 then d1 := 0; end if;
  s := 0;
  for i in 1..10 loop s := s + v[i] * (12 - i); end loop;
  d2 := (s * 10) % 11; if d2 = 10 then d2 := 0; end if;
  return d1 = v[10] and d2 = v[11];
end;
$$;

create function interno.cnpj_valido(p_cnpj text)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  c_p1 constant int[] := array[5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2];
  c_p2 constant int[] := array[6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2];
  v int[];
  s int;
  d1 int;
  d2 int;
begin
  if p_cnpj !~ '^\d{14}$' or p_cnpj ~ '^(\d)\1{13}$' then
    return false;
  end if;
  v := array(select pg_catalog.substr(p_cnpj, i, 1)::int from pg_catalog.generate_series(1, 14) i);
  s := 0;
  for i in 1..12 loop s := s + v[i] * c_p1[i]; end loop;
  d1 := case when s % 11 < 2 then 0 else 11 - s % 11 end;
  s := 0;
  for i in 1..13 loop s := s + v[i] * c_p2[i]; end loop;
  d2 := case when s % 11 < 2 then 0 else 11 - s % 11 end;
  return d1 = v[13] and d2 = v[14];
end;
$$;

-- Forma canônica da chave, ou chave_pix_invalida. Nunca grava o texto recebido em erro ou log.
create function interno.normalizar_chave_pix(p_tipo text, p_chave text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_txt text := pg_catalog.btrim(coalesce(p_chave, ''));
  v_dig text := pg_catalog.regexp_replace(coalesce(p_chave, ''), '\D', '', 'g');
begin
  case p_tipo
    when 'cpf' then
      if interno.cpf_valido(v_dig) and v_txt ~ '^[0-9. -]+$' then
        return v_dig;
      end if;
    when 'cnpj' then
      if interno.cnpj_valido(v_dig) and v_txt ~ '^[0-9./ -]+$' then
        return v_dig;
      end if;
    when 'celular' then
      if v_txt ~ '^\+?[0-9() .-]+$' then
        if pg_catalog.char_length(v_dig) = 11 then
          v_dig := '55' || v_dig;
        end if;
        -- 55 + DDD (11 a 99) + 9 dígitos começando por 9
        if v_dig ~ '^55[1-9][1-9]9\d{8}$' then
          return '+' || v_dig;
        end if;
      end if;
    when 'email' then
      v_txt := pg_catalog.lower(v_txt);
      if pg_catalog.char_length(v_txt) <= 77 and v_txt ~ '^[a-z0-9._%+-]+@[a-z0-9-]+(\.[a-z0-9-]+)+$' then
        return v_txt;
      end if;
    when 'aleatoria' then
      v_txt := pg_catalog.lower(v_txt);
      if v_txt ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
        return v_txt;
      end if;
    else
      null;
  end case;
  perform interno.falhar('chave_pix_invalida');
  return null;
end;
$$;

-- Máscara mostrada fora do fluxo do organizador (recebe a chave já normalizada). Nome que a F06 usa.
create function public.mascarar_chave_pix(p_tipo text, p_chave text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case p_tipo
    when 'cpf' then '***.' || pg_catalog.substr(p_chave, 4, 3) || '.' || pg_catalog.substr(p_chave, 7, 3) || '-**'
    when 'cnpj' then '**.' || pg_catalog.substr(p_chave, 3, 3) || '.' || pg_catalog.substr(p_chave, 6, 3) || '/'
                     || pg_catalog.substr(p_chave, 9, 4) || '-**'
    when 'celular' then '(' || pg_catalog.substr(p_chave, 4, 2) || ') *****-' || pg_catalog.right(p_chave, 4)
    when 'email' then pg_catalog.left(p_chave, 1) || '***' || pg_catalog.substr(p_chave, pg_catalog.strpos(p_chave, '@'))
    when 'aleatoria' then pg_catalog.left(p_chave, 4) || '…' || pg_catalog.right(p_chave, 4)
  end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Prazos (D-13.20): fechamento futuro, até o máximo; selo depois da conciliação e antes da abertura.

create function interno.validar_prazos(p_fecha_em timestamptz, p_regras jsonb)
returns void
language plpgsql
stable
set search_path = ''
as $$
declare
  v_conciliacao timestamptz := p_fecha_em + (p_regras ->> 'conciliacao')::interval;
  v_selo timestamptz := p_fecha_em + (p_regras ->> 'selo')::interval;
begin
  if p_fecha_em is null or p_fecha_em <= pg_catalog.now() then
    perform interno.falhar('fechamento_no_passado');
  end if;
  if p_fecha_em > (p_regras ->> 'fechamento_maximo')::timestamptz then
    perform interno.falhar('fechamento_apos_maximo');
  end if;
  if v_selo <= v_conciliacao or v_selo >= (p_regras ->> 'abertura_lotericas')::timestamptz then
    perform interno.falhar('selo_apos_abertura_lotericas');
  end if;
end;
$$;

-- Cotas (D-13.3, L-12): mínimos e teto da configuração; a arrecadação cheia compra ao menos um jogo.
create function interno.validar_cotas(p_cota_ct bigint, p_total int, p_max int, p_regras jsonb)
returns void
language plpgsql
immutable
set search_path = ''
as $$
begin
  if p_cota_ct is null or p_cota_ct < (p_regras ->> 'cota_min_ct')::bigint then
    perform interno.falhar('cota_invalida');
  end if;
  if p_total is null or p_total < 1 or p_total > (p_regras ->> 'total_cotas_max')::int then
    perform interno.falhar('total_cotas_invalido');
  end if;
  if p_max is null or p_max < 1 or p_max > p_total then
    perform interno.falhar('max_por_pessoa_invalido');
  end if;
  if p_cota_ct * p_total < (p_regras ->> 'preco_base_ct')::bigint then
    perform interno.falhar('arrecadacao_insuficiente');
  end if;
end;
$$;

-- Inteiro de um campo jsonb, ou o erro do campo.
create function interno.campo_inteiro(p_campos jsonb, p_chave text, p_erro text)
returns bigint
language plpgsql
immutable
set search_path = ''
as $$
declare v jsonb := p_campos -> p_chave;
begin
  if pg_catalog.jsonb_typeof(v) <> 'number' or (v #>> '{}')::numeric <> pg_catalog.trunc((v #>> '{}')::numeric)
     or pg_catalog.abs((v #>> '{}')::numeric) > 9007199254740991 then
    perform interno.falhar(p_erro);
  end if;
  return (v #>> '{}')::bigint;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Projeção do rascunho (B01–B05). Nunca traz a chave em claro.

create function interno.projetar_rascunho(p_bolao_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'id', b.id, 'nome', b.nome, 'cor', b.cor, 'estado', b.estado, 'concurso_id', b.concurso_id,
    'codigo', (select c.codigo from public.convite c
                where c.bolao_id = b.id and c.finalidade = 'participacao' and c.revogado_em is null
                order by c.criado_em desc limit 1),
    'cota_ct', b.cota_ct, 'total_cotas', b.total_cotas, 'max_por_pessoa', b.max_por_pessoa,
    'fecha_em', b.fecha_em, 'conciliacao_ate', b.conciliacao_ate, 'selo_limite_em', b.selo_limite_em,
    'modo_numeros', b.modo_numeros, 'formato', b.formato, 'modo_pix', b.modo_pix, 'exige_aprovacao', b.exige_aprovacao,
    'chave_pix', (select pg_catalog.jsonb_build_object('tipo', k.tipo, 'mascara', k.mascara, 'nome_recebedor', k.nome_recebedor)
                    from public.chave_pix_historico k where k.bolao_id = b.id and k.versao = 1),
    'passo_rascunho', case when exists (select 1 from public.chave_pix_historico k where k.bolao_id = b.id and k.versao = 1)
                           then 'combinados' else 'cotas' end,
    'regras', interno.regras_bolao(b.id))
  from public.bolao b
  where b.id = p_bolao_id;
$$;

-- ---------------------------------------------------------------------------------------------

create function public.editar_rascunho(p_bolao_id uuid, p_campos jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  c_chaves constant text[] := array['nome', 'cor', 'cota_ct', 'total_cotas', 'max_por_pessoa', 'fecha_em',
    'modo_numeros', 'formato', 'exige_aprovacao', 'modo_pix', 'chave_pix_tipo', 'chave_pix', 'nome_recebedor'];
  v_campos jsonb := coalesce(p_campos, '{}'::jsonb);
  v_perfil uuid;
  b public.bolao;
  v_regras jsonb;
  v_k public.chave_pix_historico;
  v_chave text;
  v_tipo text;
  v_nome_rec text;
  v_mascara text;
  v_fecha timestamptz;
begin
  b := public.travar_bolao(p_bolao_id);
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  v_perfil := interno.perfil_atual();
  if b.estado <> 'rascunho' then
    perform interno.falhar('estado_invalido');
  end if;
  if pg_catalog.jsonb_typeof(v_campos) <> 'object'
     or exists (select 1 from pg_catalog.jsonb_object_keys(v_campos) k where k <> all (c_chaves)) then
    perform interno.falhar('campo_desconhecido');
  end if;
  v_regras := interno.regras_bolao(p_bolao_id);

  if v_campos ? 'nome' then
    b.nome := pg_catalog.btrim(coalesce(v_campos ->> 'nome', ''));
    if pg_catalog.char_length(b.nome) not between (v_regras ->> 'nome_min')::int and (v_regras ->> 'nome_max')::int then
      perform interno.falhar('nome_bolao_invalido');
    end if;
  end if;
  if v_campos ? 'cor' then
    b.cor := v_campos ->> 'cor';
    if b.cor is null or b.cor <> all (array['floresta', 'esmeralda', 'ouro', 'menta']) then
      perform interno.falhar('cor_invalida');
    end if;
  end if;

  if v_campos ?| array['cota_ct', 'total_cotas', 'max_por_pessoa'] then
    if v_campos ? 'cota_ct' then b.cota_ct := interno.campo_inteiro(v_campos, 'cota_ct', 'cota_invalida'); end if;
    if v_campos ? 'total_cotas' then
      b.total_cotas := least(interno.campo_inteiro(v_campos, 'total_cotas', 'total_cotas_invalido'), 2147483647);
    end if;
    if v_campos ? 'max_por_pessoa' then
      b.max_por_pessoa := least(interno.campo_inteiro(v_campos, 'max_por_pessoa', 'max_por_pessoa_invalido'), 2147483647);
    end if;
    perform interno.validar_cotas(b.cota_ct, b.total_cotas, b.max_por_pessoa, v_regras);
  end if;

  if v_campos ? 'fecha_em' then
    begin
      v_fecha := (v_campos ->> 'fecha_em')::timestamptz;
    exception when others then
      perform interno.falhar('campo_invalido', 'fecha_em');
    end;
    perform interno.validar_prazos(v_fecha, v_regras);
    b.fecha_em := v_fecha;
    b.conciliacao_ate := v_fecha + (v_regras ->> 'conciliacao')::interval;
    b.selo_limite_em := v_fecha + (v_regras ->> 'selo')::interval;
  end if;

  if v_campos ? 'modo_numeros' then
    b.modo_numeros := v_campos ->> 'modo_numeros';
    if b.modo_numeros is null or b.modo_numeros <> all (array['sugestoes', 'surpresinha', 'manual']) then
      perform interno.falhar('campo_invalido', 'modo_numeros');
    end if;
  end if;
  if v_campos ? 'formato' then
    b.formato := v_campos ->> 'formato';
    if b.formato is null or b.formato <> all (array['so6', 'equilibrado', 'concentrado']) then
      perform interno.falhar('campo_invalido', 'formato');
    end if;
  end if;
  if v_campos ? 'exige_aprovacao' then
    if pg_catalog.jsonb_typeof(v_campos -> 'exige_aprovacao') <> 'boolean' then
      perform interno.falhar('campo_invalido', 'exige_aprovacao');
    end if;
    b.exige_aprovacao := (v_campos ->> 'exige_aprovacao')::boolean;
  end if;
  if v_campos ? 'modo_pix' then
    if v_campos ->> 'modo_pix' = 'automatico' then
      if not interno.recurso_ligado(p_bolao_id, 'abacatepay_beta') then
        perform interno.falhar('modo_pix_indisponivel');
      end if;
    elsif v_campos ->> 'modo_pix' is distinct from 'simples' then
      perform interno.falhar('campo_invalido', 'modo_pix');
    end if;
    b.modo_pix := v_campos ->> 'modo_pix';
  end if;

  update public.bolao set
    nome = b.nome, cor = b.cor, cota_ct = b.cota_ct, total_cotas = b.total_cotas, max_por_pessoa = b.max_por_pessoa,
    fecha_em = b.fecha_em, conciliacao_ate = b.conciliacao_ate, selo_limite_em = b.selo_limite_em,
    modo_numeros = b.modo_numeros, formato = b.formato, exige_aprovacao = b.exige_aprovacao, modo_pix = b.modo_pix
  where id = p_bolao_id;   -- o trigger grava atualizado_em (base da expiração de 30 dias)

  -- chave Pix versão 1: só vira vigente na publicação
  if v_campos ?| array['chave_pix_tipo', 'chave_pix', 'nome_recebedor'] then
    select k.* into v_k from public.chave_pix_historico k where k.bolao_id = p_bolao_id and k.versao = 1;
    if v_campos ? 'chave_pix' then
      v_tipo := v_campos ->> 'chave_pix_tipo';
      v_chave := interno.normalizar_chave_pix(v_tipo, v_campos ->> 'chave_pix');
      v_mascara := public.mascarar_chave_pix(v_tipo, v_chave);
    elsif v_campos ? 'chave_pix_tipo' or v_k.id is null then
      perform interno.falhar('chave_pix_invalida');
    end if;
    v_nome_rec := pg_catalog.regexp_replace(pg_catalog.btrim(coalesce(v_campos ->> 'nome_recebedor', v_k.nome_recebedor, '')), '\s+', ' ', 'g');
    if pg_catalog.char_length(v_nome_rec) not between 2 and 60 then
      perform interno.falhar('nome_recebedor_invalido');
    end if;
    if v_k.id is null then
      insert into public.chave_pix_historico (bolao_id, versao, tipo, chave_cifrada, mascara, nome_recebedor, motivo)
      values (p_bolao_id, 1, v_tipo, interno.cifrar_chave_pix(v_chave), v_mascara, v_nome_rec, 'rascunho');
    elsif v_chave is not null then
      update public.chave_pix_historico
         set tipo = v_tipo, chave_cifrada = interno.cifrar_chave_pix(v_chave), mascara = v_mascara, nome_recebedor = v_nome_rec
       where id = v_k.id;
    else
      update public.chave_pix_historico set nome_recebedor = v_nome_rec where id = v_k.id;
    end if;
    if v_chave is not null then
      perform public.registrar_evento(p_bolao_id, 'chave_pix_definida', v_perfil,
        pg_catalog.jsonb_build_object('versao', 1, 'tipo', v_tipo, 'mascara', v_mascara));
    end if;
  end if;

  return interno.projetar_rascunho(p_bolao_id);
end;
$$;

comment on function public.editar_rascunho(uuid, jsonb) is 'rpc:autenticado';

revoke execute on function interno.cpf_valido(text), interno.cnpj_valido(text), interno.normalizar_chave_pix(text, text),
  interno.validar_prazos(timestamptz, jsonb), interno.validar_cotas(bigint, int, int, jsonb),
  interno.campo_inteiro(jsonb, text, text), interno.projetar_rascunho(uuid)
  from public, anon, authenticated;
revoke execute on function public.mascarar_chave_pix(text, text) from public, anon, authenticated;
revoke execute on function public.editar_rascunho(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.editar_rascunho(uuid, jsonb) to authenticated;
grant execute on function public.mascarar_chave_pix(text, text), interno.normalizar_chave_pix(text, text) to service_role;
