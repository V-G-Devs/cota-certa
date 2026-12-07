// F16.7: POST /webhook_cota?conexao=<uuid>&webhookSecret=<s>, chamado pelo AbacatePay.
// Ordem: corpo cru → segredo da conexão → verificação (segredo + HMAC) → JSON → persistência →
// 200 → processamento em segundo plano. Logs só com conexão, evento e estado: nunca corpo, segredo
// ou query string.
import { resumirEvento, verificarWebhook } from "../_shared/infra/webhook_abacatepay.ts";
import type { DepsProcessar } from "./processar.ts";

export type DepsHandler = DepsProcessar & {
  chavePublicaHmac: string;
  /** Processa a entrada depois do 200 (EdgeRuntime.waitUntil com conexão própria em produção). */
  agendar(entradaId: string): void;
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const LIMITE_CORPO = 64 * 1024;

const json = (status: number, corpo: unknown) =>
  new Response(JSON.stringify(corpo), { status, headers: { "content-type": "application/json" } });

export function criarHandler(deps: DepsHandler) {
  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") return json(405, { codigo: "metodo_invalido" });
    const url = new URL(req.url);
    const conexao = url.searchParams.get("conexao") ?? "";
    if (!UUID.test(conexao)) return json(401, { codigo: "nao_autorizado" });

    const corpoCru = new Uint8Array(await req.arrayBuffer());
    if (corpoCru.length > LIMITE_CORPO) return json(413, { codigo: "corpo_grande" });

    const con = await deps.porta.conexaoWebhook(conexao);
    if (!con) return json(401, { codigo: "nao_autorizado" });
    const v = await verificarWebhook({
      corpoCru,
      segredoRecebido: url.searchParams.get("webhookSecret"),
      segredoEsperado: con.webhookSegredo,
      assinatura: req.headers.get("x-webhook-signature"),
      chavePublicaHmac: deps.chavePublicaHmac,
    });
    if (v !== "ok") {
      console.log(JSON.stringify({ fn: "webhook_cota", conexao, estado: v }));
      return json(401, { codigo: "nao_autorizado" });
    }

    let resumo;
    try {
      resumo = resumirEvento(JSON.parse(new TextDecoder().decode(corpoCru)));
    } catch {
      resumo = null;
    }
    if (!resumo) return json(400, { codigo: "evento_invalido" });
    if (resumo.devMode && con.ambiente === "producao") {
      console.log(
        JSON.stringify({
          fn: "webhook_cota",
          conexao,
          evento_ref: resumo.eventoRef,
          estado: "ignorada_dev",
        }),
      );
      return json(200, { ok: true, ignorada: true });
    }

    const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", corpoCru as BufferSource));
    const r = await deps.porta.registrarEntrada({
      ambiente: con.ambiente,
      contaRef: conexao,
      eventoRef: resumo.eventoRef,
      digest,
      tipo: resumo.tipo,
      cobrancaRef: resumo.cobrancaRef,
      payloadMin: resumo.payloadMin,
    });
    console.log(
      JSON.stringify({
        fn: "webhook_cota",
        conexao,
        evento_ref: resumo.eventoRef,
        estado: r.estado,
      }),
    );
    if (r.nova) deps.agendar(r.id);
    return json(200, { ok: true });
  };
}
