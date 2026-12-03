import { assertEquals } from "jsr:@std/assert@1";
import { type LerRascunho, tratarSimulacao } from "./http.ts";

const rascunho = {
  cota_ct: 2500,
  total_cotas: 40,
  formato: "so6",
  regras: { preco_base_ct: 600, dezenas_max: 15 },
};
const ok: LerRascunho = () => Promise.resolve({ data: rascunho, error: null });

function req(corpo: unknown, auth = "Bearer token-de-teste", metodo = "POST"): Request {
  return new Request("http://local/simular_jogos", {
    method: metodo,
    headers: { "content-type": "application/json", ...(auth ? { authorization: auth } : {}) },
    body: metodo === "POST" ? JSON.stringify(corpo) : undefined,
  });
}

Deno.test("simula o rascunho com as regras dele", async () => {
  const r = await tratarSimulacao(req({ bolao_id: "b1" }), () => ok);
  assertEquals(r.status, 200);
  const j = await r.json();
  assertEquals([j.jogos, j.sobraCt], [166, 400]);
  assertEquals(r.headers.get("access-control-allow-origin"), "*");
});

Deno.test("formato e ocupação do corpo valem sobre o rascunho", async () => {
  const r = await tratarSimulacao(
    req({ bolao_id: "b1", formato: "equilibrado", ocupacao_pct: 90 }),
    () => ok,
  );
  assertEquals((await r.json()).porTamanho, { "8": 2, "6": 94 });
});

Deno.test("RPC recusa: 403 sem_permissao", async () => {
  const recusa: LerRascunho = () =>
    Promise.resolve({ data: null, error: { code: "P0001", message: "sem_permissao" } });
  const r = await tratarSimulacao(req({ bolao_id: "b1" }), () => recusa);
  assertEquals([r.status, (await r.json()).erro], [403, "sem_permissao"]);
});

Deno.test("RPC com outro erro: 400 com o código, erro do Postgres vira erro_inesperado", async () => {
  const inexistente: LerRascunho = () =>
    Promise.resolve({ data: null, error: { code: "P0001", message: "bolao_inexistente" } });
  const r = await tratarSimulacao(req({ bolao_id: "b1" }), () => inexistente);
  assertEquals([r.status, (await r.json()).erro], [400, "bolao_inexistente"]);
  const cru: LerRascunho = () =>
    Promise.resolve({ data: null, error: { code: "42501", message: "permission denied" } });
  const r2 = await tratarSimulacao(req({ bolao_id: "b1" }), () => cru);
  assertEquals([r2.status, (await r2.json()).erro], [500, "erro_inesperado"]);
});

Deno.test("sem Authorization: 401", async () => {
  const r = await tratarSimulacao(req({ bolao_id: "b1" }, ""), () => ok);
  assertEquals([r.status, (await r.json()).erro], [401, "nao_autenticado"]);
});

Deno.test("corpo sem bolao_id ou formato inválido: 400", async () => {
  assertEquals((await tratarSimulacao(req({}), () => ok)).status, 400);
  const r = await tratarSimulacao(req({ bolao_id: "b1", formato: "gigante" }), () => ok);
  assertEquals([r.status, (await r.json()).erro], [400, "campo_invalido"]);
});

Deno.test("OPTIONS responde o preflight do navegador", async () => {
  const r = await tratarSimulacao(req(null, "", "OPTIONS"), () => ok);
  assertEquals(r.status, 200);
  assertEquals(r.headers.get("access-control-allow-headers")?.includes("authorization"), true);
});
