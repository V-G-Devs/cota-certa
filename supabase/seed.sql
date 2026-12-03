-- dados de desenvolvimento. A configuração megasena v1 e o concurso da Virada 2026 ficam na migração
-- 0206_seed_virada_2026.sql (precisam existir também em produção).

-- F04.1: segredos de cifra do Vault para o ambiente local (bytes aleatórios a cada reset; nunca um
-- valor fixo no repositório). Em produção, criados no Vault do projeto (F17).
do $$
declare v_nome text;
begin
  foreach v_nome in array array['cifra_chave_pix', 'chave_dados_v1', 'chave_token_cota_v1', 'cifra_dispositivo'] loop
    if not exists (select 1 from vault.secrets s where s.name = v_nome) then
      perform vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), v_nome, 'local (seed.sql)');
    end if;
  end loop;
end $$;
