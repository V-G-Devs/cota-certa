import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import vetores from "../../../../vetores/jcs.json" with { type: "json" };
import { canonicalizar } from "./jcs.ts";
import { sha256Hex } from "./hash.ts";
import { ErroDominio } from "./erros.ts";

const codigo = (f: () => unknown) => assertThrows(f, ErroDominio).codigo;

for (const c of vetores.casos) {
  Deno.test(`jcs: ${c.nome}`, async () => {
    const canonico = canonicalizar(c.entrada);
    assertEquals(canonico, c.canonico);
    assertEquals(await sha256Hex(canonico), c.sha256);
  });
}

for (const c of vetores.invalidos) {
  Deno.test(`jcs recusa: ${c.nome}`, () => {
    assertEquals(codigo(() => canonicalizar(c.entrada)), c.erro);
  });
}

Deno.test("jcs recusa undefined e Date", () => {
  assertEquals(codigo(() => canonicalizar({ a: undefined })), "valor_invalido");
  assertEquals(codigo(() => canonicalizar(new Date(0))), "valor_invalido");
});

Deno.test("jcs recusa NaN, infinito, BigInt, função, Map e surrogate baixo sozinho", () => {
  assertEquals(codigo(() => canonicalizar(NaN)), "numero_nao_inteiro");
  assertEquals(codigo(() => canonicalizar(Infinity)), "numero_nao_inteiro");
  assertEquals(codigo(() => canonicalizar(-9007199254740992)), "numero_nao_inteiro");
  assertEquals(codigo(() => canonicalizar(1n)), "valor_invalido");
  assertEquals(codigo(() => canonicalizar(() => 1)), "valor_invalido");
  assertEquals(codigo(() => canonicalizar(new Map())), "valor_invalido");
  assertEquals(codigo(() => canonicalizar([undefined])), "valor_invalido");
  assertEquals(codigo(() => canonicalizar("a\udc00b")), "texto_invalido");
  assertEquals(codigo(() => canonicalizar({ "\ud800": 1 })), "texto_invalido");
});

Deno.test("Review Focus 3: controles em forma curta e \\u00xx minúsculo; acento e emoji literais", () => {
  assertEquals(
    canonicalizar("\b\f\n\r\t\u0000\u001f\u007f"),
    '"\\b\\f\\n\\r\\t\\u0000\\u001f\u007f"',
  );
  assertEquals(canonicalizar("ação 😀 /"), '"ação 😀 /"');
  assertEquals(canonicalizar(-0), "0");
  assertEquals(canonicalizar({}), "{}");
  assertEquals(canonicalizar([]), "[]");
});
