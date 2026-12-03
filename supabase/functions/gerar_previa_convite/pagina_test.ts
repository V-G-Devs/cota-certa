// Página /b/CODIGO servida pela Pages Function (functions/b/[codigo].ts): metatags do convite.
import { assert, assertEquals, assertStringIncludes } from "jsr:@std/assert@1";
import { tratarPaginaConvite } from "./pagina.ts";

const INDEX =
  `<html><head><title>Cota Certa</title><!-- og:inicio --><meta property="og:title" content="Cota Certa"><!-- og:fim --></head><body></body></html>`;

function ctx(previa: Response | Error, chaveBorda?: string) {
  const pedidas: Request[] = [];
  return {
    pedidas,
    d: {
      urlFuncaoPrevia: "https://x.supabase.co/functions/v1/gerar_previa_convite",
      chaveBorda,
      buscarIndex: () =>
        Promise.resolve(new Response(INDEX, { headers: { "content-type": "text/html" } })),
      buscar: (r: Request) => {
        pedidas.push(r);
        return previa instanceof Error ? Promise.reject(previa) : Promise.resolve(previa);
      },
    },
  };
}
const json = (corpo: unknown, status = 200) =>
  new Response(JSON.stringify(corpo), { status, headers: { "content-type": "application/json" } });

Deno.test("injeta título, descrição e imagem do convite e repassa o IP", async () => {
  const { d, pedidas } = ctx(
    json({ titulo: "Bolão <X>", descricao: "Cota de R$ 25,00", imagem_url: "https://i/p.png" }),
    "chave-teste",
  );
  const req = new Request("https://cotacerta.app/b/firma7kq2", {
    headers: { "cf-connecting-ip": "203.0.113.9" },
  });
  const r = await tratarPaginaConvite(req, "firma7kq2", d);
  assertEquals(r.status, 200);
  const html = await r.text();
  assertStringIncludes(html, `property="og:title" content="Bolão &lt;X&gt;"`);
  assertStringIncludes(html, `property="og:url" content="https://cotacerta.app/b/FIRMA7KQ2"`);
  assert(!html.includes(`og:title" content="Cota Certa"`), "padrão substituído");
  assertEquals(new URL(pedidas[0].url).searchParams.get("codigo"), "FIRMA7KQ2");
  assertEquals(pedidas[0].headers.get("x-cota-ip-visitante"), "203.0.113.9");
  assertEquals(pedidas[0].headers.get("x-cota-chave-borda"), "chave-teste");
  assertEquals(pedidas[0].headers.get("x-forwarded-for"), null, "nunca pelo x-forwarded-for");
});

Deno.test("sem a chave da borda não repassa o IP do visitante", async () => {
  const { d, pedidas } = ctx(json({ titulo: "t", descricao: "d", imagem_url: "i" }));
  const req = new Request("https://cotacerta.app/b/FIRMA7KQ2", {
    headers: { "cf-connecting-ip": "203.0.113.9" },
  });
  await tratarPaginaConvite(req, "FIRMA7KQ2", d);
  assertEquals(pedidas[0].headers.get("x-cota-ip-visitante"), null);
  assertEquals(pedidas[0].headers.get("x-cota-chave-borda"), null);
});

Deno.test("convite inexistente ou Edge fora: serve o index com as metatags padrão", async () => {
  for (const previa of [json({ erro: "convite_inexistente" }, 404), new Error("rede")]) {
    const r = await tratarPaginaConvite(
      new Request("https://cotacerta.app/b/AAAA1"),
      "AAAA1",
      ctx(previa).d,
    );
    assertEquals(r.status, 200);
    assertStringIncludes(await r.text(), `content="Cota Certa"`);
  }
});

Deno.test("código com caracteres estranhos não vira URL arbitrária", async () => {
  const { d, pedidas } = ctx(json({ titulo: "t", descricao: "d", imagem_url: "i" }));
  await tratarPaginaConvite(new Request("https://cotacerta.app/b/x"), "ab&capa=1/../x", d);
  assertEquals(new URL(pedidas[0].url).searchParams.get("codigo"), "ABCAPA1X");
  assertEquals(new URL(pedidas[0].url).searchParams.get("capa"), null);
});
