-- X06: o serviço identifica o operador, o banco aplica papel e conflito em cada chamada.
create function interno.listar_fila_ocorrencias(
  p_operador_id uuid, p_estado text default null, p_antes_de timestamptz default null, p_limite int default 50
)
returns table(id uuid, protocolo text, tipo text, origem text, estado text, prioridade text, bolao_nome text,
  responsavel_nome_curto text, versao int, criada_em timestamptz)
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform interno.exigir_papel_equipe(p_operador_id, 'triagem');
  perform interno.registrar_auditoria_equipe(p_operador_id, 'triagem', 'fila_lida', 'ocorrencia', null, null, 'ok');

  return query
    select o.id, o.protocolo, o.tipo, o.origem, o.estado, o.prioridade, b.nome, p.nome_curto,
           o.versao, o.criada_em
      from public.ocorrencia o
      left join public.bolao b on b.id = o.bolao_id
      left join public.perfil p on p.id = o.responsavel_id
     where (p_estado is null or o.estado = p_estado)
       and (p_antes_de is null or o.criada_em < p_antes_de)
       and b.organizador_id is distinct from p_operador_id
       and not exists (
         select 1 from public.bolao_papel bp
          where bp.bolao_id = o.bolao_id and bp.perfil_id = p_operador_id and bp.ativo
       )
       and not exists (
         select 1 from public.participante pa
          where pa.bolao_id = o.bolao_id and pa.perfil_id = p_operador_id
       )
     order by case o.prioridade when 'critica' then 1 when 'alta' then 2 else 3 end, o.criada_em desc, o.id
     limit least(greatest(coalesce(p_limite, 50), 1), 100);
end;
$$;

create function interno.ler_ocorrencia_equipe(p_operador_id uuid, p_ocorrencia_id uuid, p_motivo text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare v_ocorrencia public.ocorrencia;
begin
  perform interno.exigir_papel_equipe(p_operador_id, 'triagem');
  if nullif(pg_catalog.btrim(p_motivo), '') is null then
    perform interno.falhar('motivo_obrigatorio');
  end if;

  select o.* into v_ocorrencia from public.ocorrencia o where o.id = p_ocorrencia_id;
  if not found then
    perform interno.falhar('ocorrencia_inexistente');
  end if;
  perform interno.exigir_sem_conflito(p_operador_id, v_ocorrencia.bolao_id);
  perform interno.registrar_auditoria_equipe(p_operador_id, 'triagem', 'ocorrencia_lida',
    'ocorrencia', p_ocorrencia_id, 'consulta_triagem', 'ok');

  return pg_catalog.jsonb_build_object(
    'protocolo', v_ocorrencia.protocolo, 'tipo', v_ocorrencia.tipo, 'estado', v_ocorrencia.estado,
    'versao', v_ocorrencia.versao, 'prioridade', v_ocorrencia.prioridade, 'responsavel_id', v_ocorrencia.responsavel_id,
    'relato', (select p.relato from public.ocorrencia_privado p where p.ocorrencia_id = p_ocorrencia_id),
    'dados', coalesce((
      select pg_catalog.jsonb_object_agg(d.key, d.value)
        from public.ocorrencia_privado p cross join lateral pg_catalog.jsonb_each(p.dados) d
       where p.ocorrencia_id = p_ocorrencia_id
         and d.key in ('sorteio_previsto_em', 'registrados', 'total_jogos', 'concurso_id', 'resultado_id', 'repasse_id')
         and pg_catalog.jsonb_typeof(d.value) in ('string', 'number')
    ), '{}'::jsonb),
    'decisoes', coalesce((
      select pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object('versao', d.versao, 'estado_novo', d.estado_novo, 'motivo', d.motivo,
          'nota_interna', d.nota_interna, 'decidido_em', d.decidido_em) order by d.versao)
        from public.ocorrencia_decisao d where d.ocorrencia_id = p_ocorrencia_id
    ), '[]'::jsonb),
    'bolao', (select pg_catalog.jsonb_build_object('id', b.id, 'nome', b.nome, 'estado', b.estado)
                from public.bolao b where b.id = v_ocorrencia.bolao_id)
  );
end;
$$;

create function interno.triar_ocorrencia(
  p_operador_id uuid, p_ocorrencia_id uuid, p_versao int, p_estado text, p_responsavel_id uuid,
  p_prioridade text, p_nota_interna text, p_motivo text
)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_ocorrencia public.ocorrencia;
  v_motivo text := nullif(pg_catalog.btrim(p_motivo), '');
  v_destinos text[];
  v_versao int;
begin
  perform interno.exigir_papel_equipe(p_operador_id, 'triagem');
  if v_motivo is null then
    perform interno.falhar('motivo_obrigatorio');
  end if;
  if pg_catalog.char_length(v_motivo) > 500 or pg_catalog.char_length(p_nota_interna) > 2000 then
    perform interno.falhar('texto_longo');
  end if;

  select o.* into v_ocorrencia from public.ocorrencia o where o.id = p_ocorrencia_id for update;
  if not found then
    perform interno.falhar('ocorrencia_inexistente');
  end if;
  perform interno.exigir_sem_conflito(p_operador_id, v_ocorrencia.bolao_id);
  if v_ocorrencia.versao is distinct from p_versao then
    perform interno.falhar('versao_desatualizada');
  end if;

  v_destinos := case v_ocorrencia.estado
    when 'recebida' then array['em_triagem', 'arquivada']
    when 'em_triagem' then array['em_analise', 'encerrada', 'arquivada']
    when 'em_analise' then array['encerrada', 'em_triagem']
    else '{}'::text[]
  end;
  if p_estado is null or p_estado <> all (v_destinos) then
    perform interno.falhar('transicao_invalida');
  end if;
  if p_prioridade is null or p_prioridade <> all (array['normal', 'alta', 'critica']) then
    perform interno.falhar('prioridade_invalida');
  end if;
  if p_responsavel_id is not null then
    if not exists (
      select 1 from public.equipe_papel e where e.perfil_id = p_responsavel_id
        and e.papel = 'triagem' and e.ativo and e.revogado_em is null
    ) then
      perform interno.falhar('responsavel_sem_papel');
    end if;
    perform interno.exigir_sem_conflito(p_responsavel_id, v_ocorrencia.bolao_id);
  end if;

  update public.ocorrencia o
     set estado = p_estado, versao = o.versao + 1, responsavel_id = p_responsavel_id, prioridade = p_prioridade
   where o.id = p_ocorrencia_id returning o.versao into v_versao;
  insert into public.ocorrencia_decisao (ocorrencia_id, versao, operador_id, estado_anterior, estado_novo, nota_interna, motivo)
  values (p_ocorrencia_id, v_versao, p_operador_id, v_ocorrencia.estado, p_estado, p_nota_interna, v_motivo);
  perform interno.registrar_auditoria_equipe(p_operador_id, 'triagem', 'ocorrencia_triada',
    'ocorrencia', p_ocorrencia_id, null, 'ok');
  return v_versao;
end;
$$;

revoke execute on function interno.listar_fila_ocorrencias(uuid, text, timestamptz, int),
  interno.ler_ocorrencia_equipe(uuid, uuid, text),
  interno.triar_ocorrencia(uuid, uuid, int, text, uuid, text, text, text)
  from public, anon, authenticated, cota_equipe;
grant execute on function interno.listar_fila_ocorrencias(uuid, text, timestamptz, int),
  interno.ler_ocorrencia_equipe(uuid, uuid, text),
  interno.triar_ocorrencia(uuid, uuid, int, text, uuid, text, text, text)
  to service_role;
