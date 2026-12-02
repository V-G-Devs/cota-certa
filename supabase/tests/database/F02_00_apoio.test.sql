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

-- O padrão global (0201) tira EXECUTE de PUBLIC; o apoio é chamado por todos os papéis de teste.
grant execute on all functions in schema testes to anon, authenticated, service_role;

select plan(1);
select has_schema('testes');
select * from finish();
