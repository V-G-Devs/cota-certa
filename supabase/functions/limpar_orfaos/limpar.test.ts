import { assertEquals } from "jsr:@std/assert@1";
import { criarHandler, limparOrfaos, type Orfao } from "./limpar.ts";

function depsFalsas(orfaos: Orfao[], falharEm: string[] = []) {
  const removidos: Array<[string, string[]]> = [];
  return {
    removidos,
    deps: {
      listar: () => Promise.resolve(orfaos),
      remover: (bucket: string, caminhos: string[]) => {
        if (falharEm.includes(bucket)) return Promise.reject(new Error("storage fora"));
        removidos.push([bucket, caminhos]);
        return Promise.resolve();
      },
    },
  };
}

Deno.test("agrupa por bucket e remove numa chamada por bucket", async () => {
  const { deps, removidos } = depsFalsas([
    { bucket: "bilhetes-originais", caminho: "b1/a.jpg" },
    { bucket: "bilhetes-publicos", caminho: "b1/c.jpg" },
    { bucket: "bilhetes-originais", caminho: "b2/b.jpg" },
  ]);
  assertEquals(await limparOrfaos(deps), { removidos: 3, falhas: 0 });
  assertEquals(removidos, [
    ["bilhetes-originais", ["b1/a.jpg", "b2/b.jpg"]],
    ["bilhetes-publicos", ["b1/c.jpg"]],
  ]);
});

Deno.test("nunca apaga fora dos buckets de bilhete, mesmo que a lista traga", async () => {
  const { deps, removidos } = depsFalsas([
    { bucket: "comprovantes", caminho: "b1/x.pdf" },
    { bucket: "bilhetes-originais", caminho: "b1/a.jpg" },
  ]);
  assertEquals(await limparOrfaos(deps), { removidos: 1, falhas: 0 });
  assertEquals(removidos, [["bilhetes-originais", ["b1/a.jpg"]]]);
});

Deno.test("falha num bucket não impede o outro e entra na contagem", async () => {
  const { deps, removidos } = depsFalsas(
    [
      { bucket: "bilhetes-originais", caminho: "b1/a.jpg" },
      { bucket: "bilhetes-publicos", caminho: "b1/c.jpg" },
    ],
    ["bilhetes-originais"],
  );
  assertEquals(await limparOrfaos(deps), { removidos: 1, falhas: 1 });
  assertEquals(removidos, [["bilhetes-publicos", ["b1/c.jpg"]]]);
});

Deno.test("sem órfão: não chama o Storage", async () => {
  const { deps, removidos } = depsFalsas([]);
  assertEquals(await limparOrfaos(deps), { removidos: 0, falhas: 0 });
  assertEquals(removidos, []);
});

Deno.test("handler: só POST com TOKEN_SERVICO", async () => {
  const { deps } = depsFalsas([{ bucket: "bilhetes-originais", caminho: "b1/a.jpg" }]);
  const handler = criarHandler({ tokenServico: "segredo", ...deps });
  const post = (auth?: string) =>
    new Request("http://x/limpar_orfaos", {
      method: "POST",
      headers: auth ? { Authorization: auth } : {},
    });

  assertEquals((await handler(new Request("http://x", { method: "GET" }))).status, 405);
  assertEquals((await handler(post())).status, 401);
  assertEquals((await handler(post("Bearer errado"))).status, 401);
  const ok = await handler(post("Bearer segredo"));
  assertEquals(ok.status, 200);
  assertEquals(await ok.json(), { removidos: 1, falhas: 0 });
});

Deno.test("handler: sem TOKEN_SERVICO configurado recusa tudo", async () => {
  const { deps } = depsFalsas([]);
  const handler = criarHandler({ tokenServico: "", ...deps });
  const resp = await handler(
    new Request("http://x", { method: "POST", headers: { Authorization: "Bearer " } }),
  );
  assertEquals(resp.status, 401);
});

Deno.test("handler: erro ao listar vira 500 sem detalhe", async () => {
  const handler = criarHandler({
    tokenServico: "segredo",
    listar: () => Promise.reject(new Error("banco fora: senha=xyz")),
    remover: () => Promise.resolve(),
  });
  const resp = await handler(
    new Request("http://x", { method: "POST", headers: { Authorization: "Bearer segredo" } }),
  );
  assertEquals(resp.status, 500);
  assertEquals(await resp.json(), { codigo: "erro_interno" });
});
