// Verificação do webhook do AbacatePay (pages/notificacoes/seguranca, consultada em 2026-12-07):
// 1. `webhookSecret` da URL igual ao segredo cadastrado na criação do webhook;
// 2. `X-Webhook-Signature` = base64(HMAC-SHA256(corpo cru, chave pública do AbacatePay)).
// Tudo antes de qualquer JSON.parse; comparações em tempo constante.

/** Chave pública HMAC publicada pelo AbacatePay (a mesma para todas as contas). */
export const CHAVE_PUBLICA_HMAC_ABACATEPAY =
  "t9dXRhHHo3yDEj5pVDYz0frf7q6bMKyMRmxxCPIPp3RCplBfXRxqlC6ZpiWmOqj4L63qEaeUOtrCI8P0VMUgo6iIga2ri9ogaHFs0WIIywSMg0q7RmBfybe1E5XJcfC4IW3alNqym0tXoAKkzvfEjZxV6bE0oG2zJrNNYmUCKZyV0KZ3JS8Votf9EAWWYdiDkMkpbMdPggfh1EqHlVkMiTady6jOR3hyzGEHrIz2Ret0xHKMbiqkr9HS1JhNHDX9";

/** Lida do secret `ABACATEPAY_CHAVE_PUBLICA_HMAC`, com o valor da documentação como padrão. */
export function chavePublicaHmac(): string {
  return Deno.env.get("ABACATEPAY_CHAVE_PUBLICA_HMAC") || CHAVE_PUBLICA_HMAC_ABACATEPAY;
}

/** Igualdade de strings sem curto-circuito por conteúdo; tamanho diferente é sempre falso. */
export function iguaisTempoConstante(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  const ref = x.length === y.length ? y : x; // compara x consigo mesmo para gastar o mesmo tempo
  let dif = x.length === y.length ? 0 : 1;
  for (let i = 0; i < x.length; i++) dif |= x[i] ^ ref[i];
  return dif === 0;
}

async function hmacBase64(chave: string, dados: Uint8Array): Promise<string> {
  const k = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(chave),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = new Uint8Array(await crypto.subtle.sign("HMAC", k, dados as BufferSource));
  let bin = "";
  for (const b of sig) bin += String.fromCharCode(b);
  return btoa(bin);
}

export type ResultadoVerificacao = "ok" | "segredo_invalido" | "assinatura_invalida";

export async function verificarWebhook(e: {
  corpoCru: Uint8Array;
  segredoRecebido: string | null;
  segredoEsperado: string;
  assinatura: string | null;
  chavePublicaHmac: string;
}): Promise<ResultadoVerificacao> {
  if (!iguaisTempoConstante(e.segredoRecebido ?? "", e.segredoEsperado) || !e.segredoEsperado) {
    return "segredo_invalido";
  }
  const esperada = await hmacBase64(e.chavePublicaHmac, e.corpoCru);
  if (!iguaisTempoConstante(e.assinatura ?? "", esperada)) return "assinatura_invalida";
  return "ok";
}

export type ResumoEvento = {
  eventoRef: string;
  tipo: string;
  cobrancaRef: string | null;
  devMode: boolean;
  /** Só {event, transparent: {id, amount, status}}: nada de nome, CPF ou e-mail do pagador. */
  payloadMin: {
    event: string;
    transparent: { id: string | null; amount: number | null; status: string | null };
  };
};

/** Extrai do evento (já verificado) só o mínimo que o servidor guarda. */
export function resumirEvento(evento: unknown): ResumoEvento | null {
  if (!evento || typeof evento !== "object") return null;
  const ev = evento as Record<string, unknown>;
  if (typeof ev.id !== "string" || !ev.id || typeof ev.event !== "string") return null;
  const data = (ev.data ?? {}) as Record<string, unknown>;
  const t = (data.transparent ?? {}) as Record<string, unknown>;
  const id = typeof t.id === "string" ? t.id : null;
  return {
    eventoRef: ev.id,
    tipo: ev.event,
    cobrancaRef: id,
    devMode: ev.devMode === true,
    payloadMin: {
      event: ev.event,
      transparent: {
        id,
        amount: typeof t.amount === "number" ? t.amount : null,
        status: typeof t.status === "string" ? t.status : null,
      },
    },
  };
}
