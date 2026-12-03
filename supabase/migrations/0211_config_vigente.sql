-- F02.10: configuração de um bolão e interruptores de recurso pela versão congelada (D-13.10;
-- reconciliação, itens 6 e 29; Review Focus 5).

-- Versão congelada do bolão; em rascunho sem versão, a vigente da modalidade do concurso.
create function public.config_vigente(p_bolao_id uuid)
returns public.config_loteria
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_versao uuid;
  v_modalidade text;
  v public.config_loteria;
begin
  select b.config_versao_id, c.modalidade into v_versao, v_modalidade
    from public.bolao b
    join public.concurso c on c.id = b.concurso_id
   where b.id = p_bolao_id;
  if not found then
    perform interno.falhar('bolao_inexistente');
  end if;
  if v_versao is null then
    return interno.config_atual(v_modalidade);       -- config_indisponivel se não houver
  end if;
  select cl.* into v from public.config_loteria cl where cl.id = v_versao;
  if not found then
    perform interno.falhar('config_indisponivel');
  end if;
  return v;
end;
$$;

comment on function public.config_vigente(uuid) is 'rpc:autenticado';

-- Interruptores (passe_ligado, abacatepay_beta, otp_whatsapp) da configuração congelada do bolão;
-- bolão nulo → configuração vigente da megasena (uso fora de um bolão). Flag ausente → false.
create function interno.recurso_ligado(p_bolao_id uuid, p_flag text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_flags jsonb;
begin
  if p_bolao_id is null then
    v_flags := (interno.config_atual('megasena')).flags;
  else
    v_flags := (public.config_vigente(p_bolao_id)).flags;
  end if;
  return coalesce((v_flags ->> p_flag)::boolean, false);
end;
$$;

revoke execute on function public.config_vigente(uuid) from public, anon, authenticated;
grant execute on function public.config_vigente(uuid) to authenticated;
revoke execute on function interno.recurso_ligado(uuid, text) from public, anon, authenticated;
