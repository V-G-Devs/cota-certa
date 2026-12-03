-- F06.2: interno.preparar_pagamento (só service_role) e wrapper public.servico_preparar_pagamento
-- para a Edge gerar_pix_cota. Nunca expõe a chave Pix ao cliente por RPC.

create function interno.preparar_pagamento(
  p_reserva_id uuid,
  p_ator uuid,
  p_chave_repeticao text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_reserva public.reserva;
  b public.bolao;
  v_part public.participante;
  v_chave_vig public.chave_pix_historico;
  v_chave_usada public.chave_pix_historico;
  v_pag public.pagamento;
  v_reutilizado boolean := false;
  v_aviso jsonb := null;
  v_masc_ant text;
  v_codigo text;
  v_min_cota int;
  v_qtd_cotas int;
  v_base_txid text;
  v_txid text;
  v_k int;
  v_chave_rep text := nullif(pg_catalog.btrim(coalesce(p_chave_repeticao, '')), '');
  v_chave_rep_ins text;
begin
  select r.* into v_reserva from public.reserva r where r.id = p_reserva_id;
  if not found then
    perform interno.falhar('reserva_inexistente');
  end if;

  b := public.travar_bolao(v_reserva.bolao_id);
  select r.* into v_reserva from public.reserva r where r.id = p_reserva_id;

  select pa.* into v_part from public.participante pa where pa.id = v_reserva.participante_id;
  if v_part.perfil_id is distinct from p_ator then
    perform interno.falhar('sem_permissao');
  end if;

  if v_reserva.estado <> 'ativa' then
    perform interno.falhar('reserva_nao_ativa');
  end if;

  select k.* into v_chave_vig
    from public.chave_pix_historico k
   where k.bolao_id = b.id
     and k.vigente_desde is not null
     and k.vigente_ate is null
   order by k.versao desc
   limit 1;
  if not found then
    perform interno.falhar('sem_recebedor_pix');
  end if;

  -- Aviso de chave pendente (D06): existe versão do recebedor criada depois da reserva e sem ciência.
  if v_chave_vig.versao > 1
     and (
       (v_reserva.versao_recebedor_id is not null and v_reserva.versao_recebedor_id <> v_chave_vig.id)
       or v_chave_vig.vigente_desde > v_reserva.criada_em
     )
     and not exists (
       select 1 from public.ciencia_chave_pix ci
        where ci.participante_id = v_part.id
          and ci.chave_versao_id = v_chave_vig.id
     ) then
    select k.mascara into v_masc_ant
      from public.chave_pix_historico k
     where k.bolao_id = b.id and k.versao < v_chave_vig.versao
     order by k.versao desc
     limit 1;
    v_aviso := pg_catalog.jsonb_build_object(
      'versao_id', v_chave_vig.id,
      'mascara_anterior', v_masc_ant,
      'mascara_nova', v_chave_vig.mascara,
      'alterada_em', v_chave_vig.vigente_desde
    );
  end if;

  -- 1) Reutiliza tentativa mais recente da reserva em aguardando|informado|divergente na versão vigente.
  select p.* into v_pag
    from public.pagamento p
   where p.reserva_id = p_reserva_id
     and p.recebedor_versao_id = v_chave_vig.id
     and p.estado in ('aguardando', 'informado', 'divergente')
   order by p.criado_em desc, p.id desc
   limit 1;

  if found then
    v_reutilizado := true;
    v_chave_usada := v_chave_vig;
  else
    -- Depois de fecha_em (ou bolão não aberto), só devolve tentativa existente.
    if b.estado <> 'aberto' or pg_catalog.now() >= b.fecha_em then
      select p.* into v_pag
        from public.pagamento p
       where p.reserva_id = p_reserva_id
         and p.estado in ('aguardando', 'informado', 'divergente', 'confirmado', 'verificacao_pendente')
       order by p.criado_em desc, p.id desc
       limit 1;
      if found then
        v_reutilizado := true;
        select k.* into v_chave_usada
          from public.chave_pix_historico k
         where k.id = coalesce(v_pag.recebedor_versao_id, v_chave_vig.id);
      else
        perform interno.falhar('bolao_fechado');
      end if;
    else
      -- Tentativa nova: aplica gancho de suspensão (F02/F15).
      perform interno.exigir_sem_suspensao(p_ator, b.id);

      select pg_catalog.upper(c.codigo) into v_codigo
        from public.convite c
       where c.bolao_id = b.id
         and c.finalidade = 'participacao'
         and c.revogado_em is null
         and (c.expira_em is null or c.expira_em > pg_catalog.now())
       order by c.criado_em desc
       limit 1;
      v_codigo := coalesce(v_codigo, 'BOLAO');

      select pg_catalog.min(c.numero), pg_catalog.count(*)::int
        into v_min_cota, v_qtd_cotas
        from public.cota c
       where c.reserva_id = p_reserva_id;

      v_base_txid := v_codigo || 'C'
        || case when coalesce(v_min_cota, 0) < 10 then '0' || coalesce(v_min_cota, 0)::text
                else v_min_cota::text end;

      v_txid := v_base_txid;
      if exists (select 1 from public.pagamento p where p.bolao_id = b.id and p.txid = v_txid) then
        v_k := 2;
        loop
          v_txid := v_base_txid || 'R' || v_k::text;
          exit when not exists (select 1 from public.pagamento p where p.bolao_id = b.id and p.txid = v_txid);
          v_k := v_k + 1;
        end loop;
      end if;

      -- Evita colisão na chave_repeticao se a mesma chave já pertence a uma tentativa antiga de outra versão.
      v_chave_rep_ins := v_chave_rep;
      if v_chave_rep_ins is not null and exists (
        select 1 from public.pagamento p
         where p.reserva_id = p_reserva_id and p.chave_repeticao = v_chave_rep_ins
      ) then
        v_chave_rep_ins := null;
      end if;

      insert into public.pagamento (
        bolao_id, reserva_id, recebedor_versao_id, meio, estado,
        valor_esperado_ct, txid, expira_em, chave_repeticao
      )
      values (
        b.id, v_reserva.id, v_chave_vig.id, 'pix_chave', 'aguardando',
        v_reserva.total_ct, v_txid, v_reserva.expira_em, v_chave_rep_ins
      )
      returning * into v_pag;

      update public.cota c
         set estado = 'aguardando_pagamento'
       where c.reserva_id = v_reserva.id
         and c.estado = 'reservada';

      perform public.registrar_evento(
        b.id, 'pix_instruido', p_ator,
        pg_catalog.jsonb_build_object('cotas', coalesce(v_qtd_cotas, 0))
      );

      v_reutilizado := false;
      v_chave_usada := v_chave_vig;
    end if;
  end if;

  return pg_catalog.jsonb_build_object(
    'pagamento_id', v_pag.id,
    'txid', v_pag.txid,
    'valor_ct', v_pag.valor_esperado_ct,
    'chave', interno.decifrar_chave_pix(v_chave_usada.chave_cifrada),
    'nome_recebedor', v_chave_usada.nome_recebedor,
    'mascara_chave', v_chave_usada.mascara,
    'expira_em', coalesce(v_pag.expira_em, v_reserva.expira_em),
    'estado', v_pag.estado,
    'reutilizado', v_reutilizado,
    'aviso_chave_pendente', v_aviso
  );
end;
$$;

-- Wrapper PostgREST para a Edge gerar_pix_cota (service_role apenas; resolve auth_id -> perfil.id).
create function public.servico_preparar_pagamento(
  p_reserva_id uuid,
  p_auth_id uuid,
  p_chave_repeticao text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_perfil uuid;
begin
  select p.id into v_perfil from public.perfil p where p.auth_id = p_auth_id;
  if v_perfil is null then
    perform interno.falhar('sem_permissao');
  end if;
  return interno.preparar_pagamento(p_reserva_id, v_perfil, p_chave_repeticao);
end;
$$;

revoke execute on function interno.preparar_pagamento(uuid, uuid, text) from public, anon, authenticated;
grant execute on function interno.preparar_pagamento(uuid, uuid, text) to service_role;

revoke execute on function public.servico_preparar_pagamento(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.servico_preparar_pagamento(uuid, uuid, text) to service_role;
