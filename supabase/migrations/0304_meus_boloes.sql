-- F03.5: lista "Seus bolões" (A05), versão mínima. A F04.7 troca o corpo com create or replace e a
-- mesma assinatura: preenche contagens e passo_rascunho e implementa o cursor, mantendo chaves e ordem.

create function public.listar_meus_boloes(p_cursor text default null, p_limite int default 30)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_perfil uuid;
  v_itens jsonb;
begin
  v_perfil := interno.perfil_atual();
  with papel as (
    -- um papel por bolão, por prioridade organizador > coorganizador > participante
    select distinct on (bp.bolao_id) bp.bolao_id, bp.papel
      from public.bolao_papel bp
     where bp.perfil_id = v_perfil and bp.ativo
     order by bp.bolao_id,
              case bp.papel when 'organizador' then 1 when 'coorganizador' then 2 else 3 end
  ), visiveis as (
    select b.id, b.nome, b.cor, b.estado, pa.papel, c.nome as concurso_nome, b.fecha_em,
           c.sorteio_previsto_em, b.total_cotas, b.atualizado_em,
           case when b.estado in ('encerrado', 'cancelado') then 3
                when b.estado = 'rascunho' then 2
                else 1 end as grupo
      from papel pa
      join public.bolao b on b.id = pa.bolao_id
      join public.concurso c on c.id = b.concurso_id
     where b.estado <> 'rascunho' or pa.papel = 'organizador'
  ), pagina as (
    select v.*
      from visiveis v
     order by v.grupo,
              case when v.grupo = 1 then v.fecha_em end asc nulls last,
              case when v.grupo <> 1 then v.atualizado_em end desc,
              v.id
     limit greatest(coalesce(p_limite, 30), 0)
  )
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
           'bolao_id', p.id, 'nome', p.nome, 'cor', p.cor, 'estado', p.estado, 'papel', p.papel,
           'concurso_nome', p.concurso_nome, 'fecha_em', p.fecha_em,
           'sorteio_previsto_em', p.sorteio_previsto_em, 'total_cotas', p.total_cotas,
           'atualizado_em', p.atualizado_em, 'contagens', null, 'passo_rascunho', null)
         order by p.grupo,
                  case when p.grupo = 1 then p.fecha_em end asc nulls last,
                  case when p.grupo <> 1 then p.atualizado_em end desc,
                  p.id), '[]'::jsonb)
    into v_itens
    from pagina p;
  return pg_catalog.jsonb_build_object('itens', v_itens, 'proximo_cursor', null);
end;
$$;

comment on function public.listar_meus_boloes(text, int) is 'rpc:autenticado';

revoke execute on function public.listar_meus_boloes(text, int) from public, anon, authenticated;
grant execute on function public.listar_meus_boloes(text, int) to authenticated;
