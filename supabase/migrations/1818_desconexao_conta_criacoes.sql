-- PGX-402 (integração PGX-404 + PGX-405): a contagem que segura os segredos de uma conexão soma as
-- cobranças na janela de reconciliação (1815) e as criações em andamento (1816), um POST ao provedor
-- cuja resposta ainda não foi registrada. A desconexão, conexoes_para_limpar e apagar_segredos_conexao
-- usam esta mesma função, então nenhuma delas apaga a chave de que a recuperação ainda precisa.
create or replace function interno.cobrancas_abertas_conexao(p_conexao_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select case when p_conexao_id is null then 0
              else (select count(*)::int from interno.cobrancas_reconciliaveis(p_conexao_id::text))
                   + interno.criacoes_em_andamento_conexao(p_conexao_id)
         end;
$$;
