-- Apoio comum dos testes de banco (reconciliação, item 13). Sem begin/rollback: o esquema `testes`
-- persiste entre os arquivos de teste (roda antes deles por ordem alfabética). Idempotente.
-- Não vai para produção: só existe no banco onde `supabase test db` roda.
create extension if not exists pgtap with schema extensions;
create schema if not exists testes;
grant usage on schema testes to anon, authenticated, service_role;
-- funções acrescentadas nas tarefas F02.3, F02.4 e F02.6; cenários em _apoio/F02_cenarios.psql (F02.6)

-- ===== F02.3: usuários e sessão =====
-- Cria auth.users + perfil e devolve perfil.id (a F03 passa a criar o perfil por trigger).
create or replace function testes.criar_usuario(p_telefone text, p_nome text default null)
returns uuid language plpgsql as $$
declare v_auth uuid := gen_random_uuid(); v_perfil uuid;
begin
  insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at)
  values (v_auth, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          p_telefone, now(), now(), now());
  insert into public.perfil (auth_id, nome, nome_curto, verificado_em)
  values (v_auth, p_nome, split_part(p_nome, ' ', 1), now())
  on conflict (auth_id) do nothing;
  select id into v_perfil from public.perfil where auth_id = v_auth;
  return v_perfil;
end $$;

-- Só grava os claims do JWT (mantém o papel atual). Para testar funções de `interno`.
create or replace function testes.definir_claims(p_perfil_id uuid, p_autenticado_ha interval default interval '1 minute')
returns void language plpgsql as $$
declare v_auth uuid;
begin
  select auth_id into v_auth from public.perfil where id = p_perfil_id;
  perform set_config('request.jwt.claims', json_build_object(
    'sub', v_auth, 'role', 'authenticated',
    'amr', json_build_array(json_build_object('method', 'otp',
      'timestamp', extract(epoch from now() - p_autenticado_ha)::bigint)))::text, true);
end $$;

-- Claims + papel `authenticated`. Para testar RLS e RPCs rpc:*.
create or replace function testes.entrar_como(p_perfil_id uuid, p_autenticado_ha interval default interval '1 minute')
returns void language plpgsql as $$
begin
  perform set_config('role', 'none', true);  -- volta ao dono para ler o perfil, de qualquer papel
  perform testes.definir_claims(p_perfil_id, p_autenticado_ha);
  perform set_config('role', 'authenticated', true);
end $$;

create or replace function testes.entrar_anonimo()
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  perform set_config('role', 'anon', true);
end $$;

create or replace function testes.entrar_servico()
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  perform set_config('role', 'service_role', true);
end $$;

-- Volta ao papel da sessão (postgres) e limpa os claims.
create or replace function testes.sair()
returns void language plpgsql as $$
begin
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims', '', true);
end $$;

-- ===== F02.4: configuração =====
-- Valores padrão da configuração (os da F02.5). Literais até a F02.5; depois lidos da linha megasena v1.
create or replace function testes.config_padrao_json()
returns table(faixas jsonb, limites_canal jsonb, politicas_prazo jsonb, flags jsonb)
language sql as $$
  select
    '[{"faixa":"sena","acertos":6},{"faixa":"quina","acertos":5},{"faixa":"quadra","acertos":4}]'::jsonb,
    '{"amigos":{"nome_min":3,"nome_max":40,"cota_padrao_ct":2500,"total_cotas_padrao":40,"max_por_pessoa_padrao":4,"participantes_max":50,"cota_min_ct":100,"total_cotas_max":100,"dezenas_min":6,"dezenas_max":15}}'::jsonb,
    '{"fechamento_padrao":"2026-12-30T18:00:00-03:00","fechamento_maximo":"2026-12-30T20:00:00-03:00","abertura_lotericas":"2026-12-31T08:00:00-03:00","conciliacao_duracao":"02:00:00","selo_apos_fechamento":"04:00:00","reserva_validade":"48:00:00","oferta_fila_validade":"06:00:00","lembrete_reserva_antes":"06:00:00","rascunho_expira":"30 days","premio_pendente":"5 days","exclusao_prazo":"30 days","aviso_registro_desde":"2026-12-31T12:00:00-03:00","alerta_equipe_registro":"2026-12-31T15:00:00-03:00","limite_registro":"2026-12-31T17:00:00-03:00","encerrar_sem_recebi_dias":15,"prazo_repasse_dias":5}'::jsonb,
    '{"passe_ligado": false, "abacatepay_beta": false, "otp_whatsapp": false}'::jsonb
$$;

-- Insere uma versão `publicada` com os valores padrão e os ajustes pedidos.
create or replace function testes.inserir_config(
  p_modalidade text, p_versao int,
  p_vigencia tstzrange default tstzrange('2026-12-01', null),
  p_ajuste_prazos jsonb default '{}', p_aliquota_ir_bp int default 3000,
  p_preco_base_ct bigint default 600, p_ajuste_flags jsonb default '{}')
returns uuid language plpgsql as $$
declare v_id uuid;
begin
  insert into public.config_loteria (modalidade, versao, vigencia, estado, publicada_em, motivo,
    universo, base, preco_base_ct, faixas, limites_canal, aliquota_ir_bp, limite_resgate_ct,
    prazo_resgate_dias, reserva_min, politicas_prazo, flags)
  select p_modalidade, p_versao, p_vigencia, 'publicada', now(), 'teste',
    60, 6, p_preco_base_ct, d.faixas, d.limites_canal, p_aliquota_ir_bp, 225920,
    90, 1, d.politicas_prazo || p_ajuste_prazos, d.flags || p_ajuste_flags
  from testes.config_padrao_json() d
  returning id into v_id;
  return v_id;
end $$;

-- O padrão global (0201) tira EXECUTE de PUBLIC; o apoio é chamado por todos os papéis de teste.
grant execute on all functions in schema testes to anon, authenticated, service_role;

select plan(1);
select has_schema('testes');
select * from finish();
