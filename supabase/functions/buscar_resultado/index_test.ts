import { assertEquals } from "jsr:@std/assert@1";
import { criarHandler } from "./index.ts";

const caixa = JSON.parse(
  await Deno.readTextFile(new URL("./fixtures/caixa_megasena.json", import.meta.url)),
);
const comunitaria = JSON.parse(
  await Deno.readTextFile(new URL("./fixtures/comunitaria_megasena.json", import.meta.url)),
);

const TOKEN = "segredo-tarefas-teste";
const CONCURSO_ID = "00000000-0000-0000-0000-000000000099";

Deno.test("buscar_resultado recusa POST sem token com 401", async () => {
  const handler = criarHandler({
    tokenTarefas: TOKEN,
    urlCaixa: "https://caixa.invalid/{concurso}",
    urlComunitaria: "https://comunitaria.invalid/{concurso}",
    fetchFn: () => Promise.resolve(new Response("{}")),
    propor: () => Promise.resolve("r1"),
    alertar: () => Promise.resolve(),
  });

  const resp = await handler(
    new Request("http://localhost/buscar_resultado", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ concurso_id: CONCURSO_ID, concurso_numero: 2950 }),
    }),
  );
  assertEquals(resp.status, 401);
});

Deno.test("buscar_resultado com duas fontes iguais propoe api_caixa uma vez", async () => {
  const propostas: Array<{
    concursoId: string;
    origem: string;
    dezenas: number[];
    fonteHashHex: string;
  }> = [];
  const alertas: Array<{ concursoId: string; motivo: string }> = [];

  const handler = criarHandler({
    tokenTarefas: TOKEN,
    urlCaixa: "https://caixa.invalid/{concurso}",
    urlComunitaria: "https://comunitaria.invalid/{concurso}",
    fetchFn: (url) => {
      const s = String(url);
      if (s.includes("caixa.invalid")) {
        return Promise.resolve(new Response(JSON.stringify(caixa), { status: 200 }));
      }
      return Promise.resolve(new Response(JSON.stringify(comunitaria), { status: 200 }));
    },
    propor: (args) => {
      propostas.push({
        concursoId: args.concursoId,
        origem: args.origem,
        dezenas: args.dezenas,
        fonteHashHex: args.fonteHashHex,
      });
      return Promise.resolve("res-uuid-1");
    },
    alertar: (concursoId, motivo) => {
      alertas.push({ concursoId, motivo });
      return Promise.resolve();
    },
  });

  const resp = await handler(
    new Request("http://localhost/buscar_resultado", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${TOKEN}`,
      },
      body: JSON.stringify({ concurso_id: CONCURSO_ID, concurso_numero: 2950 }),
    }),
  );

  assertEquals(resp.status, 200);
  const corpo = await resp.json();
  assertEquals(corpo, { acao: "propor", origem: "api_caixa", resultado_id: "res-uuid-1" });
  assertEquals(propostas.length, 1);
  assertEquals(propostas[0].origem, "api_caixa");
  assertEquals(propostas[0].dezenas, [4, 10, 17, 29, 44, 55]);
  assertEquals(propostas[0].fonteHashHex.length, 64);
  assertEquals(alertas.length, 0);
});

Deno.test("buscar_resultado com JSON inesperado das duas fontes alerta so se pedido", async () => {
  const alertas: Array<{ concursoId: string; motivo: string }> = [];

  const handler = criarHandler({
    tokenTarefas: TOKEN,
    urlCaixa: "https://caixa.invalid/{concurso}",
    urlComunitaria: "https://comunitaria.invalid/{concurso}",
    fetchFn: () => Promise.resolve(new Response(JSON.stringify({ mudou: true }), { status: 200 })),
    propor: () => {
      throw new Error("nao deveria propor lixo");
    },
    alertar: (concursoId, motivo) => {
      alertas.push({ concursoId, motivo });
      return Promise.resolve();
    },
  });

  const r1 = await handler(
    new Request("http://localhost/buscar_resultado", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${TOKEN}` },
      body: JSON.stringify({ concurso_id: CONCURSO_ID, concurso_numero: 2950 }),
    }),
  );
  assertEquals(r1.status, 200);
  assertEquals(alertas.length, 0);

  const r2 = await handler(
    new Request("http://localhost/buscar_resultado", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${TOKEN}` },
      body: JSON.stringify({
        concurso_id: CONCURSO_ID,
        concurso_numero: 2950,
        alertar_sem_resultado: true,
      }),
    }),
  );
  assertEquals(r2.status, 200);
  assertEquals(alertas, [{ concursoId: CONCURSO_ID, motivo: "sem_resultado_api" }]);
});

Deno.test("buscar_resultado manda a chave do proxy so para a CAIXA, nunca para a comunitaria", async () => {
  for (const chaveProxyCaixa of ["chave-proxy-teste", ""]) {
    const vistos = new Map<string, string | null>();
    const handler = criarHandler({
      tokenTarefas: TOKEN,
      chaveProxyCaixa,
      urlCaixa: "https://borda.invalid/api/caixa/{concurso}",
      urlComunitaria: "https://comunitaria.invalid/{concurso}",
      fetchFn: (url, init) => {
        const s = String(url);
        vistos.set(
          s.includes("borda.invalid") ? "caixa" : "comunitaria",
          new Headers(init?.headers).get("x-cota-chave-proxy"),
        );
        const corpo = s.includes("borda.invalid") ? caixa : comunitaria;
        return Promise.resolve(new Response(JSON.stringify(corpo), { status: 200 }));
      },
      propor: () => Promise.resolve("r1"),
      alertar: () => Promise.resolve(),
    });

    const resp = await handler(
      new Request("http://localhost/buscar_resultado", {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${TOKEN}` },
        body: JSON.stringify({ concurso_id: CONCURSO_ID, concurso_numero: caixa.numero }),
      }),
    );
    assertEquals(resp.status, 200);
    assertEquals(vistos.get("caixa"), chaveProxyCaixa || null);
    assertEquals(vistos.get("comunitaria"), null);
  }
});
