// Edge de serviço `processar_resultado` (F11.7): recebe lote {itens: [{bolao_id, resultado_id}]},
// confere cada bolão com `conferirLista` do domínio F01 e grava via `interno.aplicar_resultado`.
import { comBanco, type Sql } from "../_shared/infra/banco.ts";
import { criarHandler, type RpcServico } from "./processar.ts";

const tokenTarefas = Deno.env.get("TOKEN_TAREFAS") ?? Deno.env.get("TOKEN_SERVICO") ?? "";

const rpcBanco: RpcServico = (nome, params) =>
  comBanco((sql) =>
    sql.begin(async (tx) => {
      await tx`select set_config('request.jwt.claims', '{"role":"service_role"}', true)`;
      if (nome === "ler_entrada_conferencia") {
        const rows = await tx<{ entrada: unknown }[]>`
          select interno.ler_entrada_conferencia(
            ${String(params.p_bolao_id)}::uuid,
            ${String(params.p_resultado_id)}::uuid
          ) as entrada
        `;
        return rows[0].entrada;
      }
      const confJson = sql.json(params.p_conferencia as Parameters<Sql["json"]>[0]);
      const rows = await tx<{ res: unknown }[]>`
        select interno.aplicar_resultado(
          ${String(params.p_bolao_id)}::uuid,
          ${String(params.p_resultado_id)}::uuid,
          ${confJson}
        ) as res
      `;
      return rows[0].res;
    })
  );

if (import.meta.main) {
  Deno.serve(
    criarHandler({
      tokenTarefas,
      rpc: rpcBanco,
    }),
  );
}
