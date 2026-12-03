-- F06.6: interno.expirar_reservas com pg_cron (a cada minuto) e liberação de cotas.
-- Reserva com "Já paguei" (informado|divergente|confirmado) não vence antes do fechamento (reconciliação item 22).
-- Reserva cujo expira_em >= bolao.fecha_em fica protegida até conciliacao_ate (F08, D-01, L-08).
-- Job de sistema: não chama interno.exigir_sem_suspensao.

create function interno.expirar_reservas(
  p_limite int default 500,
  p_agora timestamptz default now()
)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_bolao_id uuid;
  b public.bolao;
  r record;
  c record;
  v_qtd_cotas int;
  v_pag_exp int;
  v_perfil uuid;
  v_total int := 0;
  v_exp_no_bolao int;
  v_cand_ids uuid[];
begin
  -- Seleciona lote ordenado por expira_em até p_limite.
  select array_agg(sub.id order by sub.expira_em, sub.id)
    into v_cand_ids
    from (
      select r0.id, r0.expira_em
        from public.reserva r0
        join public.bolao b0 on b0.id = r0.bolao_id
       where r0.estado = 'ativa'
         and b0.estado = 'aberto'
         and r0.expira_em <= p_agora
         and r0.expira_em < b0.fecha_em
         and not exists (
           select 1 from public.pagamento p0
            where p0.reserva_id = r0.id
              and p0.estado in ('informado', 'divergente', 'confirmado')
         )
       order by r0.expira_em, r0.id
       limit greatest(coalesce(p_limite, 500), 0)
    ) sub;

  if v_cand_ids is null or pg_catalog.cardinality(v_cand_ids) = 0 then
    return 0;
  end if;

  -- Um lock por bolão, na ordem de bolao_id.
  for v_bolao_id in
    select distinct r1.bolao_id
      from public.reserva r1
     where r1.id = any (v_cand_ids)
     order by r1.bolao_id
  loop
    b := public.travar_bolao(v_bolao_id);
    if b.estado <> 'aberto' then
      continue;
    end if;

    v_exp_no_bolao := 0;
    for r in
      select r2.*
        from public.reserva r2
       where r2.id = any (v_cand_ids)
         and r2.bolao_id = v_bolao_id
         and r2.estado = 'ativa'
         and r2.expira_em <= p_agora
         and r2.expira_em < b.fecha_em
         and not exists (
           select 1 from public.pagamento p2
            where p2.reserva_id = r2.id
              and p2.estado in ('informado', 'divergente', 'confirmado')
         )
       order by r2.expira_em, r2.id
    loop
      update public.reserva set estado = 'expirada' where id = r.id;

      v_qtd_cotas := 0;
      for c in
        select x.id from public.cota x where x.reserva_id = r.id order by x.numero
      loop
        perform interno.revogar_verificacao_cota(c.id);
        v_qtd_cotas := v_qtd_cotas + 1;
      end loop;

      update public.cota
         set estado = 'livre',
             reserva_id = null,
             titular_id = null,
             nota_compartilhamento = null
       where reserva_id = r.id;

      with exp as (
        update public.pagamento p
           set estado = 'expirado'
         where p.reserva_id = r.id
           and p.estado = 'aguardando'
        returning 1
      )
      select pg_catalog.count(*)::int into v_pag_exp from exp;

      perform public.registrar_evento(
        v_bolao_id, 'reserva_expirada', null,
        pg_catalog.jsonb_build_object('cotas', v_qtd_cotas)
      );
      if v_pag_exp > 0 then
        perform public.registrar_evento(
          v_bolao_id, 'pagamento_expirado', null,
          pg_catalog.jsonb_build_object('reserva_id', r.id)
        );
      end if;

      select pa.perfil_id into v_perfil from public.participante pa where pa.id = r.participante_id;
      perform interno.enfileirar_aviso(
        v_perfil,
        'reserva_expirada',
        v_bolao_id,
        'reserva:' || r.id::text || ':expirada'
      );

      v_exp_no_bolao := v_exp_no_bolao + 1;
      v_total := v_total + 1;
    end loop;

    if v_exp_no_bolao > 0 then
      perform interno.ofertar_vaga(v_bolao_id);
    end if;
  end loop;

  return v_total;
end;
$$;

revoke execute on function interno.expirar_reservas(int, timestamptz) from public, anon, authenticated;
grant execute on function interno.expirar_reservas(int, timestamptz) to service_role;

select cron.schedule('expirar-reservas', '* * * * *', $$select interno.expirar_reservas()$$);
