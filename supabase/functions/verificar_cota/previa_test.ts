import { assertEquals, assertFalse, assertStringIncludes } from "jsr:@std/assert@1";
import { comPrevia, previaVerificacao } from "./previa.ts";

const url = "https://cotacerta.app";
const dados = {
  cota: { numero: 7, total_cotas: 36, situacao: "paga_incluida" as const, nome: "Bia Pessoa" },
  bolao: { nome: "Nossa Virada" },
  lista: { codigo_publico: "C028-3EBE" },
};

Deno.test("preview usa número da cota e situação, sem nomes", () => {
  const previa = previaVerificacao(dados, url + "/");
  assertEquals(previa.titulo, "Cota verificada · Cota Certa");
  assertStringIncludes(
    previa.descricao,
    "Cota 7 de 36 · paga e incluída nos jogos · lista C028-3EBE",
  );
  assertEquals(previa.imagem_url, url + "/og/verificacao.png");
  assertFalse(/Bia Pessoa|Nossa Virada/.test(JSON.stringify(previa)));
});

Deno.test("ausente e inativa não recebem título de cota verificada", () => {
  assertEquals(previaVerificacao(null, url).titulo, "Código não encontrado · Cota Certa");
  assertEquals(
    previaVerificacao({ cota: { situacao: "inativa" } }, url).titulo,
    "Código não encontrado · Cota Certa",
  );
});

Deno.test("formato previa devolve 200 cacheável para ausente e conserva erro de limite", async () => {
  const buscar = comPrevia(
    (req) =>
      Promise.resolve(
        new URL(req.url).searchParams.has("limite")
          ? Response.json({}, { status: 429 })
          : Response.json({}, { status: 404, headers: { "Cache-Control": "no-store" } }),
      ),
    url,
  );
  const resposta = await buscar(new Request(url + "?formato=previa"));
  assertEquals(resposta.status, 200);
  assertEquals(resposta.headers.get("cache-control"), "public, max-age=60");
  assertEquals(await resposta.json(), previaVerificacao(null, url));
  assertEquals((await buscar(new Request(url + "?formato=previa&limite=1"))).status, 429);
  assertEquals((await buscar(new Request(url))).status, 404);
});
