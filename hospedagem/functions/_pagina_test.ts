import { ok as assert, strictEqual as assertEquals } from "node:assert";
import { type Contexto, criarPagina } from "./_pagina.ts";

const html =
  '<html><head><title>Cota Certa</title></head><body><script src="flutter_bootstrap.js"></script></body></html>';
function contexto(): Contexto {
  return {
    request: new Request("https://cotacerta.app/b/ABCD?ignorar=privado", {
      headers: {
        "cf-connecting-ip": "192.0.2.1",
        "x-cota-ip-visitante": "nao-confiar",
        cookie: "nao-repassar",
      },
    }),
    params: { codigo: "ABCD&outro=valor" },
    env: {
      SUPABASE_URL: "https://projeto.supabase.co",
      CHAVE_BORDA_PREVIA: "fixture",
      ASSETS: {
        fetch: (r) => {
          assertEquals(new URL(r.url).pathname, "/");
          assertEquals(r.headers.get("cookie"), null);
          return Promise.resolve(
            new Response(html, {
              headers: { etag: "antigo", "content-length": "1", "cache-control": "no-store" },
            }),
          );
        },
      },
    },
  };
}

for (const tipo of ["b", "v"] as const) {
  Deno.test(`${tipo}: integra index, contrato Edge, IP confiavel e cache de 60 s`, async () => {
    const pagina = criarPagina(tipo, (req) => {
      const url = new URL(req.url);
      assertEquals(
        url.pathname,
        `/functions/v1/${tipo === "b" ? "gerar_previa_convite" : "verificar_cota"}`,
      );
      assertEquals(url.searchParams.get("codigo"), "ABCD&outro=valor");
      assertEquals(url.searchParams.get("outro"), null);
      assertEquals(url.searchParams.get("formato"), tipo === "v" ? "previa" : null);
      assertEquals(req.headers.get("x-cota-ip-visitante"), "192.0.2.1");
      assertEquals(req.headers.get("x-cota-chave-borda"), "fixture");
      assertEquals(req.headers.get("cookie"), null);
      assertEquals(req.redirect, "manual"); // Cloudflare rejeita "error" sem flag
      return Promise.resolve(Response.json({
        titulo: "Bolão",
        descricao: "Cota 1 de 4",
        imagem_url: "https://x/capa.png",
        telefone: "TELEFONE_PRIVADO",
        nome_completo: "NOME_COMPLETO_PRIVADO",
      }));
    });
    const resposta = await pagina(contexto());
    const texto = await resposta.text();
    assertEquals(resposta.status, 200);
    assertEquals(resposta.headers.get("cache-control"), "public, max-age=60");
    assert(resposta.headers.get("content-security-policy")?.includes("frame-ancestors 'none'"));
    assertEquals(resposta.headers.get("etag"), null);
    assertEquals(resposta.headers.get("content-length"), null);
    assert(texto.includes("flutter_bootstrap.js"));
    assert(texto.includes('content="Bolão"'));
    assert(!texto.includes("PRIVADO"));
    assert(!texto.includes("ignorar="));
  });
}

for (
  const [nome, buscar] of Object.entries({
    rede: () => Promise.reject(new Error("offline")),
    inexistente: () => Promise.resolve(new Response(null, { status: 404 })),
    limite: () => Promise.resolve(new Response(null, { status: 429 })),
    servidor: () => Promise.resolve(new Response(null, { status: 500 })),
    redirecionamento: () =>
      Promise.resolve(
        new Response(null, { status: 302, headers: { location: "https://x.invalid" } }),
      ),
    json: () => Promise.resolve(new Response("nao json")),
    contrato: () => Promise.resolve(Response.json({ titulo: 123 })),
    imagem: () =>
      Promise.resolve(Response.json({
        titulo: "Nao usar",
        descricao: "x",
        imagem_url: "javascript:alert(1)",
      })),
  })
) {
  Deno.test(`previa indisponivel (${nome}) devolve metatags genericas`, async () => {
    const r = await criarPagina("b", buscar)(contexto());
    assertEquals(r.status, 200);
    // Generica nao entra em cache: a proxima visita (ou o robo do WhatsApp) tenta de novo.
    assertEquals(r.headers.get("cache-control"), "no-store");
    assert((await r.text()).includes('content="Cota Certa · bolão entre amigos"'));
  });
}

Deno.test("Edge em partida a frio (2 s) ainda gera a previa real", async () => {
  const r = await criarPagina("b", async () => {
    await new Promise((ok) => setTimeout(ok, 2000));
    return Response.json({ titulo: "Bolão frio", descricao: "x", imagem_url: "https://x/c.png" });
  })(contexto());
  assertEquals(r.headers.get("cache-control"), "public, max-age=60");
  assert((await r.text()).includes('content="Bolão frio"'));
});

Deno.test("prazo inclui leitura do corpo e aborta a Edge", async () => {
  const chamada: { sinal?: AbortSignal } = {};
  let cancelado = false;
  const inicio = performance.now();
  const r = await criarPagina("v", (req) => {
    chamada.sinal = req.signal;
    return Promise.resolve(
      new Response(
        new ReadableStream({
          cancel() {
            cancelado = true;
          },
        }),
      ),
    );
  }, 300)(contexto());
  const duracao = performance.now() - inicio;
  assert(duracao >= 250 && duracao < 1500);
  assert(chamada.sinal?.aborted);
  assert(cancelado);
  assert((await r.text()).includes("Cota Certa · bolão entre amigos"));
});

Deno.test("fumaca: ambas as rotas exportam GET e servem app sem configuracao", async () => {
  for (const modulo of [await import("./b/[codigo].ts"), await import("./v/[codigo].ts")]) {
    const ctx = contexto();
    delete ctx.env.SUPABASE_URL;
    const resposta = await modulo.onRequestGet(ctx);
    assertEquals(resposta.status, 200);
    assert((await resposta.text()).includes("flutter_bootstrap.js"));
  }
});
