// F16.7: POST /webhook_cota?conexao=<uuid>&webhookSecret=<s>, chamado pelo AbacatePay.
// Ordem: conexão → segredo da URL (tempo constante) → tamanho declarado → corpo cru lido até o limite
// → verificação (segredo + HMAC) → JSON → persistência → 200 → processamento em segundo plano. Nada
// do corpo é lido antes de conexão e segredo baterem (revisão E7). Logs só com conexão, evento e estado: nunca corpo, segredo
// ou query string.
import {
  iguaisTempoConstante,
  resumirEvento,
  verificarWebhook,
} from "../_shared/infra/webhook_abacatepay.ts";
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

/** Lê o corpo até `limite` bytes; null (e para de ler) se passar disso. */
async function lerAteLimite(req: Request, limite: number): Promise<Uint8Array | null> {
  if (!req.body) return new Uint8Array();
  const leitor = req.body.getReader();
  const partes: Uint8Array[] = [];
  let total = 0;
  while (true) {
    const { done, value } = await leitor.read();
    if (done) break;
    total += value.length;
    if (total > limite) {
      await leitor.cancel();
      return null;
    }
    partes.push(value);
  }
  const corpo = new Uint8Array(total);
  let pos = 0;
  for (const p of partes) {
    corpo.set(p, pos);
    pos += p.length;
  }
  return corpo;
}

export function criarHandler(deps: DepsHandler) {
  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") return json(405, { codigo: "metodo_invalido" });
    const url = new URL(req.url);
    const conexao = url.searchParams.get("conexao") ?? "";
    if (!UUID.test(conexao)) return json(401, { codigo: "nao_autorizado" });

    const con = await deps.porta.conexaoWebhook(conexao);
    if (!con) return json(401, { codigo: "nao_autorizado" });
    const segredoRecebido = url.searchParams.get("webhookSecret");
    if (!segredoRecebido || !iguaisTempoConstante(segredoRecebido, con.webhookSegredo)) {
      console.log(JSON.stringify({ fn: "webhook_cota", conexao, estado: "segredo_invalido" }));
      return json(401, { codigo: "nao_autorizado" });
    }
    const declarado = Number(req.headers.get("content-length") ?? "0");
    if (declarado > LIMITE_CORPO) return json(413, { codigo: "corpo_grande" });
    const corpoCru = await lerAteLimite(req, LIMITE_CORPO);
    if (!corpoCru) return json(413, { codigo: "corpo_grande" });

    const v = await verificarWebhook({
      corpoCru,
      segredoRecebido,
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
