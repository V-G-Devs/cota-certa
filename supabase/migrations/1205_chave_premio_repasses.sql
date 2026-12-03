create function public.salvar_chave_premio(p_bolao_id uuid, p_tipo text, p_chave text)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  b public.bolao;
  p public.participante;
  v_ator uuid;
  v_chave text;
  v_mascara text;
  v_versao int;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador', 'participante', 'coorganizador']);
  b := public.travar_bolao(p_bolao_id);
  v_ator := interno.perfil_atual();
  select * into p from public.participante where bolao_id = b.id and perfil_id = v_ator;
  if not found then
    perform interno.falhar('sem_permissao');
  end if;
  if b.estado in ('encerrado', 'cancelado') then
    perform interno.falhar('estado_invalido');
  end if;
  if p_tipo is null or p_tipo not in ('cpf','telefone','email','aleatoria') then
    perform interno.falhar('chave_invalida');
  end if;

  begin
    v_chave := interno.normalizar_chave_pix(case when p_tipo = 'telefone' then 'celular' else p_tipo end, p_chave);
  exception when sqlstate 'P0001' then
    perform interno.falhar('chave_invalida');
  end;
  v_mascara := '••••' || pg_catalog.right(v_chave, 4);

  insert into public.participante_privado as priv (
    participante_id, nome_completo, pix_premio_cifrado, pix_premio_mascara, versao_pix
  ) values (
    p.id, p.nome_curto, interno.cifrar(pg_catalog.jsonb_build_object('tipo', p_tipo, 'valor', v_chave)::text),
    v_mascara, 1
  )
  on conflict (participante_id) do update set
    pix_premio_cifrado = excluded.pix_premio_cifrado,
    pix_premio_mascara = excluded.pix_premio_mascara,
    versao_pix = priv.versao_pix + 1
  returning versao_pix into v_versao;

  perform public.registrar_evento(b.id, 'chave_premio_salva', v_ator,
    pg_catalog.jsonb_build_object('chave_mascara', v_mascara));
  return pg_catalog.jsonb_build_object('chave_mascara', v_mascara, 'versao_pix', v_versao);
end;
$$;

create function public.ler_repasses(p_bolao_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare v_dias int;
begin
  perform public.exigir_papel(p_bolao_id, array['organizador']);
  v_dias := coalesce(((public.config_vigente(p_bolao_id)).politicas_prazo ->> 'prazo_repasse_dias')::int, 5);
  return (
    with itens as (
      select pp.*, p.nome_curto, coalesce(u.phone, interno.decifrar(priv.contato_cifrado)) as telefone,
        interno.decifrar(priv.pix_premio_cifrado)::jsonb as chave, c.cotas, c.primeira,
        pp.estado = 'a_pagar' and interno.agora() > r.confirmado_em + pg_catalog.make_interval(days => v_dias)
          as atrasado
      from public.rateio r join public.premio_participante pp on pp.rateio_id = r.id
      join public.participante p on p.id = pp.participante_id
      left join public.perfil per on per.id = p.perfil_id
      left join auth.users u on u.id = per.auth_id
      left join public.participante_privado priv on priv.participante_id = p.id
      cross join lateral (
        select pg_catalog.count(*) as cotas, pg_catalog.min(pc.cota_numero) as primeira
        from public.premio_cota pc where pc.rateio_id = r.id and pc.titular_id = pp.participante_id
      ) c
      where r.bolao_id = p_bolao_id and r.estado = 'confirmado'
    )
    select pg_catalog.jsonb_build_object(
      'dias_para_atraso', v_dias,
      'progresso', pg_catalog.jsonb_build_object(
        'pagos', coalesce(pg_catalog.sum(i.cotas) filter (where i.estado in ('enviado','recebido')), 0),
        'total', coalesce(pg_catalog.sum(i.cotas), 0),
        'valor_pago_ct', coalesce(pg_catalog.sum(i.valor_ct) filter (where i.estado in ('enviado','recebido')), 0),
        'valor_total_ct', coalesce(pg_catalog.sum(i.valor_ct), 0)
      ),
      'itens', coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'premio_participante_id', i.id, 'nome_curto', i.nome_curto, 'telefone', i.telefone,
        'cotas', i.cotas, 'valor_ct', i.valor_ct, 'estado', i.estado,
        'chave', i.chave, 'sem_chave', i.chave is null,
        'enviado_em', i.enviado_em, 'recebido_em', i.recebido_em, 'comprovante_id', i.comprovante_id,
        'atrasado', i.atrasado, 'contestacao_motivo', i.contestacao_motivo
      ) order by i.primeira), '[]'::jsonb)
    ) from itens i
  );
end;
$$;

comment on function public.salvar_chave_premio(uuid, text, text) is 'rpc:autenticado';
comment on function public.ler_repasses(uuid) is 'rpc:autenticado';
revoke execute on function public.salvar_chave_premio(uuid, text, text), public.ler_repasses(uuid)
  from public, anon, authenticated;
grant execute on function public.salvar_chave_premio(uuid, text, text), public.ler_repasses(uuid)
  to authenticated;

