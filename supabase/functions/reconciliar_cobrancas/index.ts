// Edge de serviço `reconciliar_cobrancas` (F16.9): chamada a cada 2 min pelo pg_cron
// (`interno.disparar_reconciliacao`) com TOKEN_SERVICO. Só monta as dependências reais.
import { criarClienteAbacatePay } from "../_shared/infra/abacatepay.ts";
import { comBanco } from "../_shared/infra/banco.ts";
import { portaReconciliarSql } from "./porta_sql.ts";
import { criarHandler } from "./reconciliar.ts";

Deno.serve(async (req) => {
  try {
    return await comBanco((sql) =>
      criarHandler({
        porta: portaReconciliarSql(sql),
        clienteAbacatePay: (chave) => criarClienteAbacatePay(chave),
        agora: () => new Date(),
        tokenServico: Deno.env.get("TOKEN_SERVICO") ?? "",
      })(req)
    );
  } catch (e) {
    console.error(
      JSON.stringify({ fn: "reconciliar_cobrancas", erro: e instanceof Error ? e.name : "erro" }),
    );
    return new Response(JSON.stringify({ codigo: "erro_interno" }), { status: 500 });
  }
});
