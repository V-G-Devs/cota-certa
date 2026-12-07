// Edge `webhook_cota` (F16.7): sem JWT (chamada pelo AbacatePay); a prova de origem é o segredo da
// conexão na URL e a assinatura HMAC. Só monta as dependências reais; a lógica está em handler.ts.
import { criarClienteAbacatePay } from "../_shared/infra/abacatepay.ts";
import { comBanco } from "../_shared/infra/banco.ts";
import { chavePublicaHmac } from "../_shared/infra/webhook_abacatepay.ts";
import { criarHandler } from "./handler.ts";
import { processarEntrada } from "./processar.ts";
import { portaWebhookSql } from "./porta_sql.ts";

declare const EdgeRuntime: { waitUntil(p: Promise<unknown>): void };

const clienteAbacatePay = (chave: string) => criarClienteAbacatePay(chave);

// A conexão do pedido fecha ao responder; o processamento em segundo plano abre a sua. Falha aqui
// deixa a entrada 'recebida', e a reconciliação (F16.9) a retoma depois de 2 min.
function agendar(entradaId: string) {
  EdgeRuntime.waitUntil(
    comBanco((sql) =>
      processarEntrada(entradaId, { porta: portaWebhookSql(sql), clienteAbacatePay })
    )
      .catch((e) =>
        console.error(
          JSON.stringify({
            fn: "webhook_cota",
            entrada: entradaId,
            erro: e instanceof Error ? e.name : "erro",
          }),
        )
      ),
  );
}

Deno.serve(async (req) => {
  try {
    return await comBanco((sql) =>
      criarHandler({
        porta: portaWebhookSql(sql),
        clienteAbacatePay,
        chavePublicaHmac: chavePublicaHmac(),
        agendar,
      })(req)
    );
  } catch (e) {
    // 500 faz o AbacatePay reenviar; nada do pedido vai para o log.
    console.error(
      JSON.stringify({ fn: "webhook_cota", erro: e instanceof Error ? e.name : "erro" }),
    );
    return new Response(JSON.stringify({ codigo: "erro_interno" }), { status: 500 });
  }
});
