import { deepStrictEqual, strictEqual as assertEquals } from "node:assert";
import { type ContextoProxy, criarProxyCaixa } from "./_proxy_caixa.ts";

const CHAVE = "chave-de-teste-proxy";

function contexto(opcoes: { chave?: string | null; concurso?: string; env?: string } = {}) {
  const headers = new Headers();
  const chave = opcoes.chave === undefined ? CHAVE : opcoes.chave;
  if (chave !== null) headers.set("x-cota-chave-proxy", chave);
  return {
    request: new Request(`https://cotacerta.app/api/caixa/${opcoes.concurso ?? "2900"}`, {
      headers,
    }),
    params: { concurso: opcoes.concurso ?? "2900" },
    env: { CHAVE_PROXY_CAIXA: opcoes.env === undefined ? CHAVE : opcoes.env },
  } satisfies ContextoProxy;
}

function buscaQueRegistra(resposta: () => Promise<Response>) {
  const chamadas: Request[] = [];
  const buscar = (r: Request) => {
    chamadas.push(r);
    return resposta();
  };
  return { chamadas, buscar };
}

const respostaCaixa = () =>
  Promise.resolve(
    new Response('{"numero":2900,"listaDezenas":["01"]}', {
      status: 200,
      headers: { "content-type": "application/json", "set-cookie": "nao-repassar" },
    }),
  );

Deno.test("sem a chave do proxy responde 401 e nao chama a CAIXA", async () => {
  const { chamadas, buscar } = buscaQueRegistra(respostaCaixa);
  const resposta = await criarProxyCaixa(buscar)(contexto({ chave: null }));
  assertEquals(resposta.status, 401);
  assertEquals(chamadas.length, 0);
});

Deno.test("chave errada ou chave ausente na borda respondem 401", async () => {
  for (
    const ctx of [
      contexto({ chave: "outra" }),
      contexto({ env: "" }),
      contexto({ chave: "", env: "" }),
    ]
  ) {
    const { chamadas, buscar } = buscaQueRegistra(respostaCaixa);
    const resposta = await criarProxyCaixa(buscar)(ctx);
    assertEquals(resposta.status, 401);
    assertEquals(chamadas.length, 0);
  }
});

Deno.test("concurso que nao e numero positivo responde 400 e nao chama a CAIXA", async () => {
  for (const concurso of ["abc", "0", "-1", "12a", "1.5", "../loteca", "", "1234567"]) {
    const { chamadas, buscar } = buscaQueRegistra(respostaCaixa);
    const resposta = await criarProxyCaixa(buscar)(contexto({ concurso }));
    assertEquals(resposta.status, 400, concurso);
    assertEquals(chamadas.length, 0, concurso);
  }
});

Deno.test("busca so a Mega-Sena na CAIXA, sem repassar a chave nem cabecalhos do pedido", async () => {
  const { chamadas, buscar } = buscaQueRegistra(respostaCaixa);
  await criarProxyCaixa(buscar)(contexto({ concurso: "2900" }));
  assertEquals(chamadas.length, 1);
  assertEquals(
    chamadas[0].url,
    "https://servicebus2.caixa.gov.br/portaldeloterias/api/megasena/2900",
  );
  assertEquals(chamadas[0].method, "GET");
  // O fetch da Cloudflare rejeita redirect "error" sem a flag fetch_redirect_error; com "manual",
  // um 3xx chega como resposta e vira 502, sem seguir o redirecionamento.
  assertEquals(chamadas[0].redirect, "manual");
  assertEquals(chamadas[0].headers.get("x-cota-chave-proxy"), null);
  assertEquals(chamadas[0].headers.get("accept"), "application/json");
});

Deno.test("CAIXA 200 repassa o JSON sem cache e sem cabecalhos dela", async () => {
  const { buscar } = buscaQueRegistra(respostaCaixa);
  const resposta = await criarProxyCaixa(buscar)(contexto());
  assertEquals(resposta.status, 200);
  deepStrictEqual(await resposta.json(), { numero: 2900, listaDezenas: ["01"] });
  assertEquals(resposta.headers.get("content-type"), "application/json");
  assertEquals(resposta.headers.get("cache-control"), "no-store");
  assertEquals(resposta.headers.get("set-cookie"), null);
});

Deno.test("CAIXA fora do ar, bloqueando ou devolvendo HTML responde 502", async () => {
  const casos = [
    () => Promise.resolve(new Response("<html>Azion</html>", { status: 403 })),
    () => Promise.resolve(new Response("erro", { status: 500 })),
    () =>
      Promise.resolve(
        new Response('{"numero":1}', { status: 302, headers: { location: "https://x.invalid" } }),
      ),
    () => Promise.resolve(new Response("<html>ok?</html>", { status: 200 })),
    () => Promise.reject(new TypeError("rede")),
  ];
  for (const caso of casos) {
    const { buscar } = buscaQueRegistra(caso);
    const resposta = await criarProxyCaixa(buscar)(contexto());
    assertEquals(resposta.status, 502);
    assertEquals(resposta.headers.get("cache-control"), "no-store");
  }
});

Deno.test("CAIXA que nao responde dentro do prazo responde 504", async () => {
  const buscar = (r: Request) =>
    new Promise<Response>((_, rejeitar) =>
      r.signal.addEventListener("abort", () => rejeitar(r.signal.reason), { once: true })
    );
  const resposta = await criarProxyCaixa(buscar, 20)(contexto());
  assertEquals(resposta.status, 504);
});
