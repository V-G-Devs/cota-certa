import { assertEquals, assertNotEquals } from "jsr:@std/assert@1";
import { sha256Hex } from "../dominio/hash.ts";
import {
  criarVerificacao,
  normalizarCodigoCota,
  normalizarCodigoSelo,
} from "./verificacao_publica.ts";

const token = "0123456789abcdef".repeat(4);
const selo = "c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541";

Deno.test("aceita selo curto, sem hífen e hash completo", () => {
  for (const curto of ["C028-3EBE", "c0283ebe"]) {
    assertEquals(normalizarCodigoSelo(curto), { codigo: "C028-3EBE", hashHex: null });
  }
  assertEquals(normalizarCodigoSelo(selo), { codigo: "C028-3EBE", hashHex: selo });
  assertEquals(normalizarCodigoSelo("ZZZZ-0000"), null);
});

Deno.test("extrai o token real da URL e do código impresso", () => {
  for (
    const codigo of [
      token.toUpperCase(),
      `https://cotacerta.app/v/${token}`,
      `cotacerta.app/v/${token}`,
      `CC-FIRMA26-07-${token}`,
    ]
  ) {
    assertEquals(normalizarCodigoCota(codigo), token);
  }
  for (const codigo of ["   ", "K7Q2", `https://exemplo.test/v/${token}`]) {
    assertEquals(normalizarCodigoCota(codigo), null);
  }
});

Deno.test("cota pública limita por IP e tem a mesma resposta para códigos inválidos ou inexistentes", async () => {
  const chaves: string[] = [];
  const hashes: string[] = [];
  const verificar = criarVerificacao("cota", {
    consumir: (chave) => Promise.resolve(chaves.push(chave) <= 2),
    porToken: (hash) => {
      hashes.push(hash);
      return Promise.resolve(null);
    },
    porSelo: () => Promise.reject(new Error("ramo inesperado")),
  });
  const req = (codigo: string) =>
    new Request(`https://exemplo.test/verificar_cota?codigo=${codigo}`, {
      headers: { "x-forwarded-for": "cliente-forjou, 192.0.2.2" },
    });
  const invalida = await verificar(req("invalida"));
  const ausente = await verificar(req(token));
  assertEquals(invalida.status, 404);
  assertEquals(ausente.status, 404);
  assertEquals(await invalida.json(), await ausente.json());
  assertEquals(hashes, [await sha256Hex(token)]);
  assertEquals(ausente.headers.get("cache-control"), "no-store");
  assertEquals((await verificar(req(token))).status, 429);
  assertEquals(chaves, Array(3).fill("v:192.0.2.2"));
});

Deno.test("lista pública distingue ambiguidade e exige correspondência de código e hash", async () => {
  const chamadas: (string | null)[][] = [];
  const verificar = criarVerificacao("lista", {
    consumir: () => Promise.resolve(true),
    porToken: () => Promise.reject(new Error("ramo inesperado")),
    porSelo: (codigo, hash) => {
      chamadas.push([codigo, hash]);
      return Promise.resolve(hash ? { lista: { hash_hex: hash } } : { ambiguo: true });
    },
  });
  const req = (query: string) => new Request(`https://exemplo.test/verificar_lista?${query}`);
  assertEquals(await (await verificar(req("codigo=c0283ebe"))).json(), { ambiguo: true });
  assertEquals((await verificar(req(`codigo=C028-3EBE&hash=${selo}`))).status, 200);
  assertEquals((await verificar(req(`codigo=FFFF-FFFF&hash=${selo}`))).status, 404);
  assertEquals(chamadas, [["C028-3EBE", null], ["C028-3EBE", selo]]);
  const preflight = await verificar(new Request(req("").url, { method: "OPTIONS" }));
  assertEquals(preflight.status, 204);
  assertNotEquals(preflight.headers.get("access-control-allow-origin"), null);
});
