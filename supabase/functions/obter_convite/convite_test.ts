import { assertEquals, assertMatch } from "jsr:@std/assert@1";
import {
  type Dependencias,
  hashIp,
  ipDaRequisicao,
  normalizarCodigo,
  respostaConvite,
  type ResumoConvite,
  tratarObterConvite,
} from "./convite.ts";

Deno.test("normaliza minúsculas e espaços", () =>
  assertEquals(normalizarCodigo(" firma-7kq2 "), "FIRMA7KQ2"));
Deno.test("revogado vira 410", () =>
  assertEquals(respostaConvite({ situacao: "revogado" } as never).status, 410));
Deno.test("inexistente vira 404", () =>
  assertEquals(respostaConvite({ situacao: "inexistente" } as never).status, 404));
Deno.test("limite vira 429 muitas_tentativas", () =>
  assertEquals(respostaConvite({ situacao: "limite" } as never), {
    status: 429,
    corpo: { erro: "muitas_tentativas" },
  }));

Deno.test("IP é o primeiro item do x-forwarded-for", () => {
  const r = new Request("http://x/", { headers: { "x-forwarded-for": "203.0.113.7, 10.0.0.1" } });
  assertEquals(ipDaRequisicao(r), "203.0.113.7");
  assertEquals(ipDaRequisicao(new Request("http://x/")), "");
});

Deno.test("hash do IP: hex de 64, nunca o IP", async () => {
  const h = await hashIp("203.0.113.7");
  assertMatch(h, /^[0-9a-f]{64}$/);
  assertEquals(h.includes("203"), false);
});

const ok: ResumoConvite = {
  situacao: "ok",
  bolao: { nome: "Bolão da Firma 2026", estado: "aberto" },
} as ResumoConvite;

function deps(sobre: Partial<Dependencias> = {}): Dependencias & { vistos: unknown[] } {
  const vistos: unknown[] = [];
  return {
    vistos,
    usuarioDoToken: (t) => Promise.resolve(t === "token-bom" ? "auth-1" : null),
    servicoObterConvite: (codigo, authId, ip) => {
      vistos.push({ codigo, authId, ip });
      return Promise.resolve({ data: ok, error: null });
    },
    ...sobre,
  };
}

function req(qs: string, headers: Record<string, string> = {}, metodo = "GET"): Request {
  return new Request(`http://local/obter_convite${qs}`, { method: metodo, headers });
}

Deno.test("GET normaliza, passa o hash do IP e sem usuário quando anônimo", async () => {
  const d = deps();
  const r = await tratarObterConvite(
    req("?codigo=%20firma7kq2%20", { "x-forwarded-for": "203.0.113.7" }),
    d,
  );
  assertEquals(r.status, 200);
  assertEquals(r.headers.get("cache-control"), "no-store");
  assertEquals((await r.json()).situacao, "ok");
  const v = d.vistos[0] as { codigo: string; authId: string | null; ip: string };
  assertEquals(v.codigo, "FIRMA7KQ2");
  assertEquals(v.authId, null);
  assertEquals(v.ip, await hashIp("203.0.113.7"));
});

Deno.test("com JWT válido passa o sub; JWT inválido vira anônimo", async () => {
  const d = deps();
  await tratarObterConvite(req("?codigo=FIRMA7KQ2", { authorization: "Bearer token-bom" }), d);
  await tratarObterConvite(req("?codigo=FIRMA7KQ2", { authorization: "Bearer ruim" }), d);
  assertEquals((d.vistos[0] as { authId: string }).authId, "auth-1");
  assertEquals((d.vistos[1] as { authId: string | null }).authId, null);
});

Deno.test("código vazio ou longo demais: 404 sem chamar o banco", async () => {
  const d = deps();
  assertEquals((await tratarObterConvite(req("?codigo="), d)).status, 404);
  assertEquals((await tratarObterConvite(req("?codigo=" + "A".repeat(40)), d)).status, 404);
  assertEquals(d.vistos.length, 0);
});

Deno.test("OPTIONS responde CORS; POST é 405", async () => {
  const d = deps();
  assertEquals((await tratarObterConvite(req("", {}, "OPTIONS"), d)).status, 200);
  assertEquals((await tratarObterConvite(req("?codigo=X", {}, "POST"), d)).status, 405);
});

Deno.test("erro do banco vira 500 sem detalhe", async () => {
  const d = deps({
    servicoObterConvite: () =>
      Promise.resolve({ data: null, error: { message: "boom", code: "XX000" } }),
  });
  const r = await tratarObterConvite(req("?codigo=FIRMA7KQ2"), d);
  assertEquals(r.status, 500);
  assertEquals(await r.json(), { erro: "erro_inesperado" });
});
