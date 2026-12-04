import { assertEquals } from "jsr:@std/assert@1";
import { criarHandler, endpointAceito, statusDaResposta } from "./handler.ts";

function falhar(): never {
  throw new Error("chamada inesperada");
}

function requisicao(token?: string) {
  return new Request("http://local/enviar_push_pendente", {
    method: "POST",
    headers: token ? { Authorization: `Bearer ${token}` } : {},
  });
}

Deno.test("401 sem token ou com token errado", async () => {
  const handler = criarHandler({ tokenEsperado: "t", rpc: falhar, enviar: falhar });
  for (const token of [undefined, "x"]) {
    assertEquals((await handler(requisicao(token))).status, 401);
  }
});

Deno.test("envia o payload e devolve o resultado por dispositivo, inclusive falha isolada", async () => {
  const chamadas: unknown[] = [];
  const payloads: unknown[] = [];
  const handler = criarHandler({
    tokenEsperado: "t",
    rpc: (nome, params) => {
      chamadas.push([nome, params]);
      return Promise.resolve(
        nome === "lote_push_pendente"
          ? [{
            notificacao_id: "n1",
            lote_id: "l1",
            titulo: "T",
            corpo: "C",
            link: "/avisos",
            dispositivos: ["d1", "d2", "d3"].map((id) => ({
              dispositivo_id: id,
              endpoint: `https://push.exemplo/${id}`,
              p256dh: "k",
              auth: "a",
            })),
          }]
          : null,
      );
    },
    enviar: (destino, payload) => {
      payloads.push(JSON.parse(payload));
      if (destino.endpoint.endsWith("d3")) throw new Error("rede");
      return Promise.resolve(destino.endpoint.endsWith("d1") ? "ok" : "expirado");
    },
  });
  const resposta = await handler(requisicao("t"));
  assertEquals(resposta.status, 200);
  assertEquals(await resposta.json(), { enviados: 1, falhas: 2 });
  assertEquals(
    payloads,
    Array.from({ length: 3 }, () => ({
      id: "n1",
      titulo: "T",
      corpo: "C",
      link: "/avisos",
    })),
  );
  assertEquals(chamadas, [
    ["lote_push_pendente", { p_limite: 100 }],
    ["registrar_resultado_push", {
      p_resultados: ["ok", "expirado", "erro"].map((status, i) => ({
        notificacao_id: "n1",
        lote_id: "l1",
        dispositivo_id: `d${i + 1}`,
        status,
      })),
    }],
  ]);
});

Deno.test("Review Focus 3: 404 e 410 do serviço de push desativam a assinatura; outras falhas tentam de novo", () => {
  assertEquals([201, 404, 410, 429, 500].map(statusDaResposta), [
    "ok",
    "expirado",
    "expirado",
    "erro",
    "erro",
  ]);
});

Deno.test("só envia para serviços de push conhecidos, por https e sem porta (sem SSRF)", () => {
  const aceitos = [
    "https://fcm.googleapis.com/fcm/send/x",
    "https://updates.push.services.mozilla.com/wpush/v2/x",
    "https://web.push.apple.com/x",
    "https://wns2-par02p.notify.windows.com/w/?token=x",
  ];
  const recusados = [
    "http://fcm.googleapis.com/fcm/send/x",
    "https://fcm.googleapis.com:8443/x",
    "https://u:s@fcm.googleapis.com/x",
    "https://127.0.0.1/x",
    "https://kong:8000/x",
    "https://push.apple.com.exemplo.com/x",
  ];
  assertEquals(aceitos.map((u) => endpointAceito(new URL(u))), aceitos.map(() => true));
  assertEquals(recusados.map((u) => endpointAceito(new URL(u))), recusados.map(() => false));
});
