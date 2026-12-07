import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1";
import { criarClienteAbacatePay, ErroAbacatePay } from "./abacatepay.ts";
import { ClienteAbacatePayFalso } from "./abacatepay_falso.ts";

type Resposta = { status?: number; corpo: unknown };

function fetchFalso(chamadas: Request[], ...respostas: Resposta[]): typeof fetch {
  let i = 0;
  return (entrada: RequestInfo | URL, init?: RequestInit) => {
    const req = new Request(entrada, init);
    chamadas.push(req);
    const r = respostas[Math.min(i++, respostas.length - 1)];
    return Promise.resolve(
      new Response(JSON.stringify(r.corpo), {
        status: r.status ?? 200,
        headers: { "content-type": "application/json" },
      }),
    );
  };
}

const cobrancaApi = {
  id: "pix_char_1",
  amount: 5000,
  status: "PENDING",
  devMode: true,
  brCode: "000201",
  brCodeBase64: "data:image/png;base64,AAA",
  platformFee: 80,
  expiresAt: "2026-12-29T13:00:00.000Z",
  externalId: "pag-1",
  metadata: { referencia: "pag-1" },
};

Deno.test("E10: valores monetários inválidos viram erro sanitizado na criação e na leitura", async () => {
  for (
    const campos of [
      { amount: -1 },
      { amount: 100.25 },
      { amount: NaN },
      { amount: Number.MAX_SAFE_INTEGER + 1 },
      { amount: "5000" },
      { amount: 100_000_001 },
      { platformFee: -1 },
      { platformFee: 0.5 },
      { platformFee: "80" },
      { platformFee: 100_000_001 },
    ]
  ) {
    const data = { ...cobrancaApi, ...campos, metadata: { dado: "conteudo_privado" } };
    const c = criarClienteAbacatePay(
      "chave_privada",
      "https://x/v2",
      fetchFalso([], { corpo: { data } }, { corpo: { data: [data] } }),
    );
    for (
      const operacao of [
        () =>
          c.criarCobrancaPix({
            valorCt: 5000,
            descricao: "x",
            expiraEmSegundos: 600,
            referencia: "p",
          }),
        () => c.consultarCobranca(cobrancaApi.id),
        () => c.listarCobrancas({ referencia: "pag-1" }),
      ]
    ) {
      const e = await assertRejects(async () => {
        await operacao();
      }, ErroAbacatePay);
      assertEquals(e.message, "abacatepay_invalido (HTTP 200)");
    }
  }
});

Deno.test("criarCobrancaPix envia centavos, validade e a referência em externalId e metadata", async () => {
  const chamadas: Request[] = [];
  const c = criarClienteAbacatePay(
    "chave_x",
    "https://x/v2",
    fetchFalso(chamadas, { corpo: { data: cobrancaApi, success: true, error: null } }),
  );
  const r = await c.criarCobrancaPix({
    valorCt: 5000,
    descricao: "Cotas 07 e 08",
    expiraEmSegundos: 2880,
    referencia: "pag-1",
  });
  assertEquals(r, {
    id: "pix_char_1",
    valorCt: 5000,
    status: "PENDING",
    brCode: "000201",
    brCodeBase64: "data:image/png;base64,AAA",
    expiraEm: "2026-12-29T13:00:00.000Z",
    taxaCt: 80,
    referencia: "pag-1",
    devMode: true,
  });
  assertEquals(chamadas[0].method, "POST");
  assertEquals(chamadas[0].url, "https://x/v2/transparents/create");
  assertEquals(chamadas[0].headers.get("authorization"), "Bearer chave_x");
  assertEquals(JSON.parse(await chamadas[0].text()), {
    method: "PIX",
    data: {
      amount: 5000,
      description: "Cotas 07 e 08",
      expiresIn: 2880,
      externalId: "pag-1",
      metadata: { referencia: "pag-1" },
    },
  });
});

Deno.test("valor abaixo de 100 centavos ou validade abaixo de 300 s é recusado sem chamar a API", async () => {
  const chamadas: Request[] = [];
  const c = criarClienteAbacatePay("k", "https://x/v2", fetchFalso(chamadas, { corpo: {} }));
  const e1 = await assertRejects(
    () =>
      c.criarCobrancaPix({ valorCt: 99, descricao: "x", expiraEmSegundos: 600, referencia: "p" }),
    ErroAbacatePay,
  );
  assertEquals(e1.codigo, "invalido");
  const e2 = await assertRejects(
    () =>
      c.criarCobrancaPix({ valorCt: 100, descricao: "x", expiraEmSegundos: 299, referencia: "p" }),
    ErroAbacatePay,
  );
  assertEquals(e2.codigo, "invalido");
  assertEquals(chamadas.length, 0);
});

Deno.test("consultarCobranca usa a listagem por id (traz o valor)", async () => {
  const chamadas: Request[] = [];
  const c = criarClienteAbacatePay(
    "k",
    "https://x/v2",
    fetchFalso(chamadas, {
      corpo: { data: [{ ...cobrancaApi, status: "PAID" }], success: true, error: null },
    }),
  );
  const r = await c.consultarCobranca("pix_char_1");
  assertEquals([r.id, r.valorCt, r.status], ["pix_char_1", 5000, "PAID"]);
  assertEquals(chamadas[0].url, "https://x/v2/transparents/list?id=pix_char_1");
});

Deno.test("consultarCobranca sem resultado vira nao_encontrada", async () => {
  const c = criarClienteAbacatePay(
    "k",
    "https://x/v2",
    fetchFalso([], { corpo: { data: [], success: true, error: null } }),
  );
  const e = await assertRejects(() => c.consultarCobranca("pix_char_9"), ErroAbacatePay);
  assertEquals(e.codigo, "nao_encontrada");
});

Deno.test("listarCobrancas filtra por externalId", async () => {
  const chamadas: Request[] = [];
  const c = criarClienteAbacatePay(
    "k",
    "https://x/v2",
    fetchFalso(chamadas, { corpo: { data: [cobrancaApi], success: true, error: null } }),
  );
  const r = await c.listarCobrancas({ referencia: "pag-1" });
  assertEquals(r.map((x) => x.id), ["pix_char_1"]);
  assertEquals(chamadas[0].url, "https://x/v2/transparents/list?externalId=pag-1");
});

Deno.test("listagem inválida não equivale à ausência de uma cobrança", async () => {
  const c = criarClienteAbacatePay(
    "chave_teste",
    "https://x/v2",
    fetchFalso([], {
      corpo: { success: true, data: null },
    }),
  );
  const e = await assertRejects(() => c.listarCobrancas({ referencia: "pag-1" }), ErroAbacatePay);
  assertEquals(e.codigo, "invalido");
});

Deno.test("criarWebhook e removerWebhook", async () => {
  const chamadas: Request[] = [];
  const c = criarClienteAbacatePay(
    "k",
    "https://x/v2",
    fetchFalso(
      chamadas,
      { corpo: { data: { id: "webh_1" }, success: true, error: null } },
      { corpo: { success: true, error: null } },
    ),
  );
  const w = await c.criarWebhook({
    nome: "Cota Certa",
    endpoint: "https://cotacerta.app/w?conexao=c1&webhookSecret=s",
    segredo: "s".repeat(32),
    eventos: ["transparent.completed"],
  });
  assertEquals(w, { id: "webh_1" });
  assertEquals(JSON.parse(await chamadas[0].text()), {
    name: "Cota Certa",
    endpoint: "https://cotacerta.app/w?conexao=c1&webhookSecret=s",
    secret: "s".repeat(32),
    events: ["transparent.completed"],
  });
  await c.removerWebhook("webh_1");
  assertEquals(chamadas[1].method, "POST");
  assertEquals(chamadas[1].url, "https://x/v2/webhooks/delete?id=webh_1");
});

Deno.test("401 por permissão vira sem_permissao; outro 401 vira nao_autorizado; nenhum vaza a chave", async () => {
  const semPermissao = criarClienteAbacatePay(
    "chave_x",
    "https://x/v2",
    fetchFalso([], {
      status: 401,
      corpo: { data: null, success: false, error: "Insufficient permissions" },
    }),
  );
  const e1 = await assertRejects(
    () => semPermissao.consultarCobranca("pix_char_1"),
    ErroAbacatePay,
  );
  assertEquals([e1.codigo, e1.status], ["sem_permissao", 401]);

  const invalida = criarClienteAbacatePay(
    "chave_x",
    "https://x/v2",
    fetchFalso([], {
      status: 401,
      corpo: { data: null, success: false, error: "Invalid API key chave_x" },
    }),
  );
  const e2 = await assertRejects(() => invalida.consultarCobranca("pix_char_1"), ErroAbacatePay);
  assertEquals(e2.codigo, "nao_autorizado");
  assert(!e2.message.includes("chave_x"), "mensagem não contém a chave");
  assert(!JSON.stringify(e2).includes("chave_x"), "erro serializado não contém a chave");
});

Deno.test("5xx, 429 e falha de rede viram indisponivel", async () => {
  for (const status of [500, 503, 429]) {
    const c = criarClienteAbacatePay(
      "k",
      "https://x/v2",
      fetchFalso([], { status, corpo: { success: false, error: "x" } }),
    );
    const e = await assertRejects(() => c.consultarCobranca("p"), ErroAbacatePay);
    assertEquals(e.codigo, "indisponivel");
  }
  const rede = criarClienteAbacatePay(
    "k",
    "https://x/v2",
    () => Promise.reject(new TypeError("network")),
  );
  const e = await assertRejects(() => rede.consultarCobranca("p"), ErroAbacatePay);
  assertEquals([e.codigo, e.status], ["indisponivel", 0]);
});

Deno.test("422 vira invalido", async () => {
  const c = criarClienteAbacatePay(
    "k",
    "https://x/v2",
    fetchFalso([], { status: 422, corpo: { success: false, error: "schema" } }),
  );
  const e = await assertRejects(
    () =>
      c.criarCobrancaPix({ valorCt: 100, descricao: "x", expiraEmSegundos: 300, referencia: "p" }),
    ErroAbacatePay,
  );
  assertEquals(e.codigo, "invalido");
});

Deno.test("falso: cria, lista por referência, paga e simula timeout depois de criar", async () => {
  const ap = new ClienteAbacatePayFalso();
  ap.timeoutDepoisDeCriar = 1;
  await assertRejects(
    () =>
      ap.criarCobrancaPix({
        valorCt: 100,
        descricao: "x",
        expiraEmSegundos: 300,
        referencia: "r1",
      }),
    ErroAbacatePay,
  );
  const lista = await ap.listarCobrancas({ referencia: "r1" });
  assertEquals(lista.length, 1, "a cobrança existe mesmo com a resposta perdida");
  ap.pagar(lista[0].id);
  assertEquals((await ap.consultarCobranca(lista[0].id)).status, "PAID");
  ap.indisponivel = true;
  const e = await assertRejects(() => ap.consultarCobranca(lista[0].id), ErroAbacatePay);
  assertEquals(e.codigo, "indisponivel");
});
