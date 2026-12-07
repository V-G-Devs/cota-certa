import { assertEquals } from "jsr:@std/assert@1";
import {
  CHAVE_PUBLICA_HMAC_ABACATEPAY,
  iguaisTempoConstante,
  resumirEvento,
  verificarWebhook,
} from "./webhook_abacatepay.ts";

const CHAVE_TESTE = "chave-publica-de-teste";
const corpo = new TextEncoder().encode('{"id":"log_1","event":"transparent.completed"}');

async function hmacBase64(chave: string, dados: Uint8Array): Promise<string> {
  const k = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(chave),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = new Uint8Array(await crypto.subtle.sign("HMAC", k, dados as BufferSource));
  return btoa(String.fromCharCode(...sig));
}

const base = { segredoRecebido: "s1", segredoEsperado: "s1", chavePublicaHmac: CHAVE_TESTE };

Deno.test("assinatura correta passa", async () => {
  const assinatura = await hmacBase64(CHAVE_TESTE, corpo);
  assertEquals(await verificarWebhook({ ...base, corpoCru: corpo, assinatura }), "ok");
});

Deno.test("um byte alterado no corpo falha", async () => {
  const assinatura = await hmacBase64(CHAVE_TESTE, corpo);
  const alterado = new TextEncoder().encode('{"id":"log_2","event":"transparent.completed"}');
  assertEquals(
    await verificarWebhook({ ...base, corpoCru: alterado, assinatura }),
    "assinatura_invalida",
  );
});

Deno.test("segredo da URL errado falha antes da assinatura", async () => {
  const assinatura = await hmacBase64(CHAVE_TESTE, corpo);
  assertEquals(
    await verificarWebhook({ ...base, segredoRecebido: "s2", corpoCru: corpo, assinatura }),
    "segredo_invalido",
  );
  assertEquals(
    await verificarWebhook({ ...base, segredoRecebido: null, corpoCru: corpo, assinatura }),
    "segredo_invalido",
  );
});

Deno.test("assinatura ausente ou de outra chave falha", async () => {
  assertEquals(
    await verificarWebhook({ ...base, corpoCru: corpo, assinatura: null }),
    "assinatura_invalida",
  );
  const outra = await hmacBase64("outra-chave", corpo);
  assertEquals(
    await verificarWebhook({ ...base, corpoCru: corpo, assinatura: outra }),
    "assinatura_invalida",
  );
});

Deno.test("comparação em tempo constante: tamanho diferente é falso", () => {
  assertEquals(iguaisTempoConstante("abc", "abc"), true);
  assertEquals(iguaisTempoConstante("abc", "abd"), false);
  assertEquals(iguaisTempoConstante("abc", "abcd"), false);
  assertEquals(iguaisTempoConstante("", ""), true);
});

Deno.test("chave pública publicada pela AbacatePay (256 caracteres)", () => {
  assertEquals(CHAVE_PUBLICA_HMAC_ABACATEPAY.length, 256);
  assertEquals(CHAVE_PUBLICA_HMAC_ABACATEPAY.startsWith("t9dXRhHHo3yDEj5p"), true);
});

Deno.test("resumo do evento descarta dados do pagador", () => {
  const evento = {
    id: "log_Qw8",
    event: "transparent.completed",
    apiVersion: 2,
    devMode: true,
    data: {
      transparent: { id: "pix_char_1", amount: 5000, status: "PAID", platformFee: 80 },
      customer: { name: "Maria Santos", email: "maria@exemplo.com", taxId: "529.***.247-**" },
      payerInformation: { method: "PIX", PIX: { name: "Maria Santos" } },
    },
  };
  const r = resumirEvento(evento);
  assertEquals(r, {
    eventoRef: "log_Qw8",
    tipo: "transparent.completed",
    cobrancaRef: "pix_char_1",
    devMode: true,
    payloadMin: {
      event: "transparent.completed",
      transparent: { id: "pix_char_1", amount: 5000, status: "PAID" },
    },
  });
  assertEquals(JSON.stringify(r).includes("Maria"), false);
});

Deno.test("resumo recusa evento sem id", () => {
  assertEquals(resumirEvento({ event: "transparent.completed" }), null);
  assertEquals(resumirEvento(null), null);
});
