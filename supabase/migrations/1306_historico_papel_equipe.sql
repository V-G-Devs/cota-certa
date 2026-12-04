-- F13 (revisão): o operador da equipe (resultado, triagem…) que age num bolão sem ser membro
-- aparecia como "participante" no histórico. Agora vira "equipe"; o papel no bolão continua
-- valendo quando a pessoa também é membro.
create or replace function public.ler_historico(p_bolao_id uuid, p_antes_seq bigint default null, p_limite int default 50)
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v_eventos jsonb;
  v_proximo bigint;
begin
  if not interno.tem_papel(p_bolao_id, array['organizador', 'coorganizador', 'participante']) then
    perform interno.falhar('sem_permissao');
  end if;
  perform public.exigir_papel(p_bolao_id, array['organizador', 'coorganizador', 'participante']);
  if p_limite is null or p_limite not between 1 and 200 then
    perform interno.falhar('limite_invalido');
  end if;

  with pagina as (
    select e.*, row_number() over (order by e.seq desc) as pos
    from public.evento_auditoria e
    where e.bolao_id = p_bolao_id and (p_antes_seq is null or e.seq < p_antes_seq)
    order by e.seq desc limit p_limite + 1
  )
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'seq', e.seq, 'tipo', e.tipo, 'ocorrido_em', e.ocorrido_em,
      'papel_ator', case
        when e.ator_ref is null then 'servico'
        when e.tipo = 'coorganizador_definido' then 'coorganizador'
        else coalesce((select bp.papel from public.bolao_papel bp
          where bp.bolao_id = e.bolao_id and bp.perfil_id = e.ator_ref
            and bp.papel in ('organizador', 'coorganizador', 'participante')
            and bp.criado_em <= e.ocorrido_em + interval '1 second'
          order by bp.criado_em desc, bp.papel limit 1),
          case when exists (select 1 from public.equipe_papel ep where ep.perfil_id = e.ator_ref
            and ep.concedido_em <= e.ocorrido_em + interval '1 second'
            and (ep.revogado_em is null or ep.revogado_em >= e.ocorrido_em)) then 'equipe' end,
          'participante')
      end,
      'dados', coalesce((select pg_catalog.jsonb_object_agg(d.key, d.value)
        from pg_catalog.jsonb_each(e.dados_publicaveis) d
        where (
          (pg_catalog.jsonb_typeof(d.value) in ('number', 'boolean')
            and d.key = any(array['ordem','concurso','versao','cotas','registrados','total','cotas_fora',
              'premiado','cotas_elegiveis','recebido_ct','diferenca_ct','dezenas_mudaram']))
          or (d.key in ('hash_hex','compromisso_hex','conteudo_hash') and d.value #>> '{}' ~ '^[0-9a-f]{64}$')
          or (d.key = 'codigo_publico' and d.value #>> '{}' ~ '^[0-9A-F]{4}-[0-9A-F]{4}$')
        )), '{}'::jsonb),
      'hash_hex', pg_catalog.encode(e.hash, 'hex'), 'hash_anterior_hex', pg_catalog.encode(e.hash_anterior, 'hex')
    ) order by e.seq desc) filter (where e.pos <= p_limite), '[]'::jsonb),
    case when count(*) > p_limite then min(e.seq) filter (where e.pos <= p_limite) end
  into v_eventos, v_proximo from pagina e;

  return pg_catalog.jsonb_build_object('eventos', v_eventos, 'proximo_antes_seq', v_proximo);
end;
$$;
