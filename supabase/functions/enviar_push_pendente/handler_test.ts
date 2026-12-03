import { assertEquals } from "jsr:@std/assert@1";
import { criarHandler } from "./handler.ts";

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
