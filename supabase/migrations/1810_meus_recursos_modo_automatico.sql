-- F16.10 (PGX-364): o cliente descobre se está no beta (meus_recursos) e o bolão automático só existe
-- para organizador do beta com conexão AbacatePay ativa. editar_rascunho e publicar_bolao (F04)
-- continuam como estão: a regra entra por gatilho em `bolao`, que vale para qualquer caminho.
-- Publicar no automático liga a versão 1 da chave à conexão ativa; é essa ligação que faz
-- interno.contexto_cobranca (F16.5) tratar o pagamento como automático. Uma troca de chave depois
-- (alterar_recebedor_pix, F06) cria versão sem conexão: os pagamentos novos voltam ao modo simples,
-- que é o lado seguro.

create function public.meus_recursos()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object('abacatepay_beta',
    coalesce((select public.no_beta_abacatepay(p.id) from public.perfil p where p.auth_id = auth.uid()), false));
$$;
comment on function public.meus_recursos() is 'rpc:autenticado';
revoke execute on function public.meus_recursos() from public, anon;
grant execute on function public.meus_recursos() to authenticated;

create function interno.bolao_modo_automatico()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare v_conexao uuid;
begin
  if new.modo_pix is distinct from 'automatico' then
    return null;
  end if;
  if (tg_op = 'INSERT' or old.modo_pix is distinct from 'automatico')
     and not public.no_beta_abacatepay(new.organizador_id) then
    perform interno.falhar('modo_pix_indisponivel');
  end if;
  if tg_op = 'UPDATE' and old.estado = 'rascunho' and new.estado <> 'rascunho' then
    select c.id into v_conexao from public.conexao_abacatepay c
     where c.organizador_id = new.organizador_id and c.status = 'ativa'
     order by (c.ambiente = 'producao') desc, c.ativada_em desc
     limit 1;
    if v_conexao is null then
      perform interno.falhar('conexao_inativa');
    end if;
    update public.chave_pix_historico k set conexao_id = v_conexao
     where k.bolao_id = new.id and k.versao = 1;
  end if;
  return null;
end;
$$;
revoke execute on function interno.bolao_modo_automatico() from public, anon, authenticated, service_role;

create trigger bolao_modo_automatico
  after insert or update of modo_pix, estado on public.bolao
  for each row execute function interno.bolao_modo_automatico();
