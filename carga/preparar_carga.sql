-- F17.8 (PGX-374): massa do teste de carga do pico de 30/12. SOMENTE no projeto de ensaio
-- (cota-certa-ensaio) ou no Supabase local descartável. Nunca contra a produção com dados reais.
--
-- Modos (-v modo=...):
--   preparar (padrão): cria :boloes bolões publicados/abertos, todos com fecha_em no MESMO minuto,
--     :cotas cotas cada, organizadores e participantes fictícios, e uma pré-venda de
--     :reservas_previas reservas de 2 cotas por bolão (reservadas, informadas e confirmadas).
--     Tudo pelas RPCs reais (criar_bolao, editar_rascunho, publicar_bolao, reservar_cotas,
--     informar_pagamento, conciliar_pagamentos_manuais), com o JWT simulado de cada usuário.
--   verificar: imprime "X de N fechados ate <fecha_em+5min>", "Y de N com candidata ate ..." e
--     confere venda dupla. -v exigir_fechados=sim falha se algum bolão não fechou no prazo;
--     -v exigir_candidata=sim falha se algum bolão não tem lista candidata no prazo (no ensaio,
--     use os dois: o plano pede "fechado com candidata até F+5").
--
-- Guarda (sempre, nos dois modos; ver docs/lancamento/resultado-carga.md):
--   1. -v confirmo_ensaio=sim é obrigatório.
--   2. -v ref_ensaio=<ref de 20 caracteres do ensaio>: o segredo `url_funcoes` do Vault DESTE banco
--      precisa começar por https://<ref>.supabase.co. O banco declara a própria identidade; errar o
--      `service` do psql para a produção falha aqui, porque o Vault da produção aponta para outro ref.
--   3. -v ref_ensaio=local só vale com `url_funcoes` ausente ou local E o concurso da Virada com
--      número 0 (seed de desenvolvimento) ou 9999 (fixture local da F17): um número real recusa.
--
-- Usuários fictícios: telefones 550091NNNNNNN (organizador N) e 550092NNNNNNN (participante N), DDD
-- 00 inexistente no Brasil. Senha de login (para o k6) só por variável de ambiente CARGA_SENHA ou
-- -v senha_carga; nunca versionada. Sem senha, os usuários existem mas não fazem login.
--
-- Uso típico (ensaio):
--   CARGA_SENHA=... psql service=cota-certa-ensaio -v confirmo_ensaio=sim -v ref_ensaio=<ref> \
--     -v boloes=500 -v cotas=40 -v fecha_em=2026-12-15T18:00:00-03:00 \
--     -v manifesto=/caminho/fora/do/repo/manifesto.json -f carga/preparar_carga.sql
--   psql service=cota-certa-ensaio -v confirmo_ensaio=sim -v ref_ensaio=<ref> -v modo=verificar \
--     -v fecha_em=2026-12-15T18:00:00-03:00 -v exigir_fechados=sim -f carga/preparar_carga.sql
\set ON_ERROR_STOP on
\set QUIET on

\if :{?modo}
\else
  \set modo preparar
\endif
\if :{?confirmo_ensaio}
\else
  \set confirmo_ensaio nao
\endif
\if :{?ref_ensaio}
\else
  \set ref_ensaio ''
\endif
\if :{?boloes}
\else
  \set boloes 500
\endif
\if :{?cotas}
\else
  \set cotas 40
\endif
\if :{?fecha_em}
\else
  \set fecha_em ''
\endif
\if :{?participantes}
\else
  \set participantes ''
\endif
\if :{?reservas_previas}
\else
  \set reservas_previas ''
\endif
\if :{?cota_ct}
\else
  \set cota_ct 1000
\endif
\if :{?exigir_fechados}
\else
  \set exigir_fechados nao
\endif
\if :{?exigir_candidata}
\else
  \set exigir_candidata nao
\endif
\if :{?senha_carga}
\else
  \getenv senha_carga CARGA_SENHA
  \if :{?senha_carga}
  \else
    \set senha_carga ''
  \endif
\endif

select set_config('carga.modo', :'modo', false) as _m,
       set_config('carga.confirmo', :'confirmo_ensaio', false) as _c,
       set_config('carga.ref', :'ref_ensaio', false) as _r,
       set_config('carga.boloes', :'boloes', false) as _b,
       set_config('carga.cotas', :'cotas', false) as _q,
       set_config('carga.fecha_em', :'fecha_em', false) as _f,
       set_config('carga.participantes', :'participantes', false) as _p,
       set_config('carga.reservas_previas', :'reservas_previas', false) as _s,
       set_config('carga.cota_ct', :'cota_ct', false) as _v,
       set_config('carga.exigir_fechados', :'exigir_fechados', false) as _e,
       set_config('carga.exigir_candidata', :'exigir_candidata', false) as _d,
       set_config('carga.senha', :'senha_carga', false) as _h \gset
\unset senha_carga

-- ---------------------------------------------------------------------------------------------
-- Guarda: falha antes de qualquer escrita.
do $guarda$
declare
  v_ref text := current_setting('carga.ref');
  v_url text;
  v_num int;
begin
  if current_setting('carga.confirmo') is distinct from 'sim' then
    raise exception 'carga_guarda: informe -v confirmo_ensaio=sim (somente no projeto de ensaio ou local)';
  end if;
  if current_setting('carga.modo') not in ('preparar', 'verificar') then
    raise exception 'carga_guarda: modo desconhecido %', current_setting('carga.modo');
  end if;
  select c.numero into v_num from public.concurso c
   where c.modalidade = 'megasena' and c.nome = 'Mega da Virada 2026';
  select s.decrypted_secret into v_url from vault.decrypted_secrets s where s.name = 'url_funcoes';
  if v_ref = 'local' then
    if v_url is not null
       and v_url !~ '^https?://(127\.0\.0\.1|localhost|kong|host\.docker\.internal)([:/]|$)' then
      raise exception 'carga_guarda: ref_ensaio=local, mas url_funcoes do Vault nao e local';
    end if;
    if v_num is null or v_num not in (0, 9999) then
      raise exception 'carga_guarda: ref_ensaio=local com concurso de numero real (%)', v_num;
    end if;
  elsif v_ref ~ '^[a-z0-9]{20}$' then
    if v_url is null or pg_catalog.strpos(v_url, 'https://' || v_ref || '.supabase.co') <> 1 then
      raise exception 'carga_guarda: url_funcoes do Vault deste banco nao pertence ao ensaio %', v_ref;
    end if;
  else
    raise exception 'carga_guarda: informe -v ref_ensaio=<ref de 20 caracteres do ensaio> (ou local)';
  end if;
end
$guarda$;

select current_setting('carga.modo') = 'verificar' as modo_verificar \gset
\if :modo_verificar
-- ---------------------------------------------------------------------------------------------
-- Verificação (somente leitura).
do $verificar$
declare
  v_fecha timestamptz;
  v_limite timestamptz;
  v_n int;
  v_fechados int;
  v_candidata int;
  v_dupla_numero int;
  v_dupla_pagamento int;
begin
  if current_setting('carga.fecha_em') = '' then
    raise exception 'carga_parametro: informe -v fecha_em=<instante ISO com fuso> no modo verificar';
  end if;
  v_fecha := current_setting('carga.fecha_em')::timestamptz;
  v_limite := v_fecha + interval '5 minutes';

  select count(*)::int,
         count(*) filter (where b.fechado_em is not null and b.fechado_em <= v_limite)::int,
         count(*) filter (where exists (select 1 from public.lista_jogos l
                                         where l.bolao_id = b.id and l.criada_em <= v_limite))::int
    into v_n, v_fechados, v_candidata
    from public.bolao b
    join public.perfil p on p.id = b.organizador_id
    join auth.users u on u.id = p.auth_id
   where u.phone like '550091%' and b.fecha_em = v_fecha;

  -- Venda dupla: a consulta do plano (a unique(bolao_id, numero) já a impede) e a que pega o que a
  -- constraint não pega: mais de um pagamento confirmado para a mesma cota.
  select count(*)::int into v_dupla_numero from (
    select c.bolao_id, c.numero from public.cota c group by 1, 2 having count(*) > 1) x;
  select count(*)::int into v_dupla_pagamento from (
    select pc.cota_id from public.pagamento_cota pc
      join public.pagamento pg on pg.id = pc.pagamento_id
     where pg.estado = 'confirmado'
     group by pc.cota_id having count(distinct pg.reserva_id) > 1) x;

  raise notice '% de % fechados ate %', v_fechados, v_n,
    pg_catalog.to_char(v_limite at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI');
  raise notice '% de % com candidata ate %', v_candidata, v_n,
    pg_catalog.to_char(v_limite at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI');
  if v_dupla_numero > 0 or v_dupla_pagamento > 0 then
    raise exception 'carga_venda_dupla: % numero(s) repetido(s), % cota(s) com 2+ pagamentos confirmados',
      v_dupla_numero, v_dupla_pagamento;
  end if;
  raise notice 'venda dupla: nenhuma';
  if v_n = 0 then
    raise exception 'carga_vazia: nenhum bolao de carga com fecha_em %', v_fecha;
  end if;
  if current_setting('carga.exigir_fechados') = 'sim' and v_fechados < v_n then
    raise exception 'carga_fechamento_atrasado: % de % fechados ate o limite', v_fechados, v_n;
  end if;
  if current_setting('carga.exigir_candidata') = 'sim' and v_candidata < v_n then
    raise exception 'carga_candidata_ausente: % de % com candidata ate o limite', v_candidata, v_n;
  end if;
end
$verificar$;
\echo VERIFICACAO CARGA OK
\else
-- ---------------------------------------------------------------------------------------------
-- Preparação. Uma transação por bolão (COMMIT dentro do bloco): progresso visível e travas curtas.
do $preparar$
declare
  v_n int := current_setting('carga.boloes')::int;
  v_cotas int := current_setting('carga.cotas')::int;
  v_cota_ct bigint := current_setting('carga.cota_ct')::bigint;
  v_p int := coalesce(nullif(current_setting('carga.participantes'), '')::int, 4 * v_n);
  v_s int := coalesce(nullif(current_setting('carga.reservas_previas'), '')::int, v_cotas / 4);
  v_fecha timestamptz := coalesce(nullif(current_setting('carga.fecha_em'), '')::timestamptz,
                                  date_trunc('minute', now()) + interval '30 minutes');
  v_senha text := current_setting('carga.senha');
  v_hash text := '';
  v_concurso uuid;
  v_max int := least(4, v_cotas);
  v_rodada text := pg_catalog.to_char(v_fecha at time zone 'America/Sao_Paulo', 'DDHH24MI');
  v_bolao uuid;
  v_codigo text;
  v_reserva uuid;
  v_itens jsonb;
  v_part int;
begin
  if v_n not between 1 and 2000 then raise exception 'carga_parametro: boloes entre 1 e 2000'; end if;
  if v_cotas < 2 then raise exception 'carga_parametro: cotas >= 2'; end if;
  if v_s < 0 or v_s * 2 > v_cotas or v_s > v_p then
    raise exception 'carga_parametro: reservas_previas (%) incompativel com cotas/participantes', v_s;
  end if;
  if date_trunc('minute', v_fecha) <> v_fecha then
    raise exception 'carga_parametro: fecha_em precisa cair no minuto cheio';
  end if;
  if v_fecha <= now() + interval '1 minute' then
    raise exception 'carga_parametro: fecha_em precisa estar no futuro (mais de 1 min)';
  end if;
  select c.id into strict v_concurso from public.concurso c
   where c.modalidade = 'megasena' and c.nome = 'Mega da Virada 2026';
  if v_senha <> '' then
    v_hash := extensions.crypt(v_senha, extensions.gen_salt('bf'));
  end if;

  -- Usuários fictícios (o trigger do Auth cria o perfil). Reaproveitados entre rodadas.
  insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, encrypted_password,
    confirmation_token, recovery_token, email_change_token_new, email_change,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  select gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         t.fone, now(), v_hash, '', '', '', '',
         '{"provider":"phone","providers":["phone"]}'::jsonb, '{"carga":true}'::jsonb, now(), now()
    from (select '550091' || lpad(i::text, 7, '0') as fone from generate_series(1, v_n) i
          union all
          select '550092' || lpad(j::text, 7, '0') from generate_series(1, v_p) j) t
   where not exists (select 1 from auth.users u where u.phone = t.fone);
  if v_hash <> '' then
    update auth.users u set encrypted_password = v_hash, updated_at = now()
     where u.phone ~ '^55009[12][0-9]{7}$';
  end if;
  insert into auth.identities (provider_id, user_id, identity_data, provider, created_at, updated_at)
  select u.id::text, u.id, jsonb_build_object('sub', u.id::text, 'phone', u.phone), 'phone', now(), now()
    from auth.users u
   where u.phone ~ '^55009[12][0-9]{7}$'
     and not exists (select 1 from auth.identities i where i.user_id = u.id and i.provider = 'phone');
  update public.perfil p
     set nome = case when u.phone like '550091%' then 'Organizador Carga ' else 'Participante Carga ' end
                || ltrim(substr(u.phone, 7), '0'),
         nome_curto = case when u.phone like '550091%' then 'Org ' else 'Part ' end || ltrim(substr(u.phone, 7), '0'),
         verificado_em = coalesce(p.verificado_em, now())
    from auth.users u
   where u.id = p.auth_id and u.phone ~ '^55009[12][0-9]{7}$';
  insert into public.aceite_conta (perfil_id, documento_id, declarou_18, origem, hash_documento)
  select p.id, d.id, true, 'web', d.hash
    from public.perfil p join auth.users u on u.id = p.auth_id
   cross join (select distinct on (dl.tipo) dl.* from public.documento_legal dl
                where dl.obrigatorio and dl.publicado_em <= now() order by dl.tipo, dl.versao desc) d
   where u.phone ~ '^55009[12][0-9]{7}$'
     and not exists (select 1 from public.aceite_conta a where a.perfil_id = p.id and a.documento_id = d.id);
  commit;

  for b in 1..v_n loop
    perform set_config('request.jwt.claims', json_build_object('sub', u.id, 'role', 'authenticated',
      'amr', json_build_array(json_build_object('method', 'otp', 'timestamp', extract(epoch from now())::bigint)))::text, false)
      from auth.users u where u.phone = '550091' || lpad(b::text, 7, '0');
    select (r ->> 'bolao_id')::uuid, r ->> 'codigo' into v_bolao, v_codigo
      from public.criar_bolao('Carga ' || v_rodada || ' ' || b, v_concurso, 'floresta',
                              'carga-criar-' || gen_random_uuid()) r;
    perform public.editar_rascunho(v_bolao, jsonb_build_object(
      'chave_pix_tipo', 'cpf', 'chave_pix', '529.982.247-25', 'nome_recebedor', 'Carga Recebedor',
      'cota_ct', v_cota_ct, 'total_cotas', v_cotas, 'max_por_pessoa', v_max,
      'modo_numeros', 'surpresinha', 'fecha_em', interno.instante_utc(v_fecha)));
    perform public.publicar_bolao(v_bolao, 'carga-pub-' || gen_random_uuid());

    v_itens := '[]'::jsonb;
    for k in 0..v_s - 1 loop
      v_part := ((b - 1) * v_s + k) % v_p + 1;
      perform set_config('request.jwt.claims', json_build_object('sub', u.id, 'role', 'authenticated',
        'amr', json_build_array(json_build_object('method', 'otp', 'timestamp', extract(epoch from now())::bigint)))::text, false)
        from auth.users u where u.phone = '550092' || lpad(v_part::text, 7, '0');
      v_reserva := (public.reservar_cotas(v_codigo, 2, 'Participante Carga ' || v_part, null, true, 1,
                    'carga-res-' || gen_random_uuid()) ->> 'reserva_id')::uuid;
      perform public.informar_pagamento(v_reserva);
      v_itens := v_itens || jsonb_build_array(jsonb_build_object('reserva_id', v_reserva, 'decisao', 'confirmar'));
    end loop;
    if v_s > 0 then
      perform set_config('request.jwt.claims', json_build_object('sub', u.id, 'role', 'authenticated',
        'amr', json_build_array(json_build_object('method', 'otp', 'timestamp', extract(epoch from now())::bigint)))::text, false)
        from auth.users u where u.phone = '550091' || lpad(b::text, 7, '0');
      perform public.conciliar_pagamentos_manuais(v_bolao, v_itens, 'carga-conc-' || gen_random_uuid());
    end if;
    commit;
    if b % 50 = 0 then
      raise notice 'carga: % de % boloes prontos', b, v_n;
    end if;
  end loop;
  perform set_config('request.jwt.claims', '', false);
  perform set_config('carga.fecha_efetivo', interno.instante_utc(v_fecha), false);
  perform set_config('carga.participantes_efetivo', v_p::text, false);
  perform set_config('carga.reservas_efetivo', v_s::text, false);
end
$preparar$;

\if :{?manifesto}
-- Manifesto para o k6: ids, códigos e telefones fictícios; nenhum segredo nem token.
\pset tuples_only on
\pset format unaligned
\o :manifesto
select jsonb_build_object(
  'fecha_em', current_setting('carga.fecha_efetivo'),
  'cotas', current_setting('carga.cotas')::int,
  'participantes', current_setting('carga.participantes_efetivo')::int,
  'reservas_previas', current_setting('carga.reservas_efetivo')::int,
  'prefixo_organizador', '550091',
  'prefixo_participante', '550092',
  'boloes', (select jsonb_agg(jsonb_build_object('i', x.i, 'id', x.id, 'codigo', x.codigo) order by x.i)
               from (select ltrim(substr(u.phone, 7), '0')::int as i, b.id, c.codigo
                       from public.bolao b
                       join public.perfil p on p.id = b.organizador_id
                       join auth.users u on u.id = p.auth_id
                       join public.convite c on c.bolao_id = b.id and c.finalidade = 'participacao'
                                            and c.revogado_em is null
                      where u.phone like '550091%'
                        and b.fecha_em = current_setting('carga.fecha_efetivo')::timestamptz) x));
\o
\pset tuples_only off
\pset format aligned
\endif

select format('CARGA PREPARADA %s boloes x %s cotas, fecha_em %s',
              count(*), current_setting('carga.cotas'), current_setting('carga.fecha_efetivo')) as resumo
  from public.bolao b
  join public.perfil p on p.id = b.organizador_id
  join auth.users u on u.id = p.auth_id
 where u.phone like '550091%' and b.fecha_em = current_setting('carga.fecha_efetivo')::timestamptz \gset
\echo :resumo
\endif
