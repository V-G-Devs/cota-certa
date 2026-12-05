-- Guarda comum de carga/preparar_carga.sql e carga/preparar_ensaio.sql (incluída por \ir).
-- Espera carga.confirmo e carga.ref (set_config) e falha antes de qualquer escrita se o banco
-- não declarar ser o ensaio (Vault url_funcoes do ref informado) ou o Supabase local de teste.
do $guarda$
declare
  v_ref text := current_setting('carga.ref');
  v_url text;
  v_num int;
begin
  if current_setting('carga.confirmo') is distinct from 'sim' then
    raise exception 'carga_guarda: informe -v confirmo_ensaio=sim (somente no projeto de ensaio ou local)';
  end if;
  select c.numero into v_num from public.concurso c
   where c.modalidade = 'megasena' and c.nome = 'Mega da Virada 2026';
  select s.decrypted_secret into v_url from vault.decrypted_secrets s where s.name = 'url_funcoes';
  if v_ref = 'local' then
    if v_url is not null
       and v_url !~ '^https?://(127\.0\.0\.1|localhost|kong|host\.docker\.internal)([:/]|$)' then
      raise exception 'carga_guarda: ref_ensaio=local, mas url_funcoes do Vault nao e local';
    end if;
    if v_num is null or v_num not in (0, 9999) then
      raise exception 'carga_guarda: ref_ensaio=local com concurso de numero real (%)', v_num;
    end if;
  elsif v_ref ~ '^[a-z0-9]{20}$' then
    if v_url is null or pg_catalog.strpos(v_url, 'https://' || v_ref || '.supabase.co') <> 1 then
      raise exception 'carga_guarda: url_funcoes do Vault deste banco nao pertence ao ensaio %', v_ref;
    end if;
  else
    raise exception 'carga_guarda: informe -v ref_ensaio=<ref de 20 caracteres do ensaio> (ou local)';
  end if;
end
$guarda$;
