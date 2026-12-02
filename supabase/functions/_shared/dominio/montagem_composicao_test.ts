import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import vetores from "../../../../vetores/montagem.json" with { type: "json" };
import { combinacoes, comporFormato, custoJogo, type Formato } from "./montagem.ts";
import { ErroDominio } from "./erros.ts";

const contar = (t: number[]) =>
  t.reduce<Record<string, number>>((m, n) => ({ ...m, [n]: (m[n] ?? 0) + 1 }), {});
const codigo = (f: () => unknown) => assertThrows(f, ErroDominio).codigo;

Deno.test("C(8,6) = 28", () => assertEquals(combinacoes(8, 6), 28));

Deno.test("combinações nas bordas", () => {
  assertEquals(combinacoes(6, 6), 1);
  assertEquals(combinacoes(5, 6), 0);
  assertEquals(combinacoes(6, -1), 0);
  assertEquals(combinacoes(60, 6), 50_063_860);
  assertEquals(combinacoes(20, 0), 1);
});

for (const c of vetores.custos) {
  Deno.test(`custo de jogo de ${c.dezenas}`, () => {
    assertEquals(custoJogo(c.dezenas, c.precoBaseCt), c.custoCt);
  });
}

Deno.test("preço base vem do parâmetro, não é fixo no código", () => {
  assertEquals(custoJogo(8, 500), 14_000);
});

for (const c of vetores.composicao) {
  Deno.test(`composição: ${c.nome}`, () => {
    const e = c.entrada as {
      formato: Formato;
      orcamentoCt: number;
      precoBaseCt: number;
      maxDezenas: number;
      maxJogos?: number;
    };
    const r = comporFormato(e.formato, e.orcamentoCt, e.precoBaseCt, e.maxDezenas, e.maxJogos);
    assertEquals(contar(r.tamanhos), c.esperado.tamanhos as Record<string, number>);
    assertEquals(
      [r.custoCt, r.sobraCt, r.motivoSobra],
      [c.esperado.custoCt, c.esperado.sobraCt, c.esperado.motivoSobra],
    );
    assertEquals(r.tamanhos, [...r.tamanhos].sort((a, b) => b - a));
    assertEquals(r.custoCt + r.sobraCt, e.orcamentoCt);
  });
}

Deno.test("orçamento negativo é divergência", () => {
  assertEquals(codigo(() => comporFormato("so6", -1, 600, 15)), "orcamento_negativo");
});

Deno.test("Review Focus 5: orçamento 500 com base 600 não compra jogo; negativo é erro", () => {
  for (const formato of ["so6", "equilibrado", "concentrado"] as Formato[]) {
    const r = comporFormato(formato, 500, 600, 15);
    assertEquals([r.tamanhos, r.custoCt, r.sobraCt], [[], 0, 500]);
    assertEquals(codigo(() => comporFormato(formato, -600, 600, 15)), "orcamento_negativo");
  }
});

Deno.test("composição recusa parâmetros inválidos", () => {
  assertEquals(codigo(() => comporFormato("so6", 1000, 0, 15)), "parametro_invalido");
  assertEquals(codigo(() => comporFormato("so6", 1000, 600, 5)), "parametro_invalido");
  assertEquals(codigo(() => comporFormato("so6", 1000.5, 600, 15)), "parametro_invalido");
  assertEquals(codigo(() => comporFormato("so6", 1000, 600, 15, -1)), "parametro_invalido");
  assertEquals(codigo(() => comporFormato("xyz" as Formato, 1000, 600, 15)), "parametro_invalido");
  assertEquals(codigo(() => custoJogo(6, 0)), "parametro_invalido");
});

Deno.test("equilibrado com maxDezenas 7 usa jogos de 7", () => {
  const r = comporFormato("equilibrado", 90_000, 600, 7);
  assertEquals(contar(r.tamanhos), { 7: 10, 6: 80 });
  assertEquals([r.custoCt, r.sobraCt], [90_000, 0]);
});

Deno.test("capacidade do canal conta também os jogos grandes", () => {
  const r = comporFormato("concentrado", 90_000, 600, 15, 3);
  assertEquals(r.tamanhos, [9, 8, 6]);
  assertEquals([r.custoCt, r.sobraCt, r.motivoSobra], [67_800, 22_200, "capacidade_canal"]);
});

Deno.test("revisão final: equilibrado com maxDezenas 6 não cria jogo de 7", () => {
  const r = comporFormato("equilibrado", 90_000, 600, 6);
  assertEquals(contar(r.tamanhos), { 6: 150 });
  assertEquals([r.custoCt, r.sobraCt], [90_000, 0]);
});

Deno.test("capacidade atingida com sobra menor que um jogo não é capacidade do canal", () => {
  const r = comporFormato("so6", 1_000, 600, 15, 1);
  assertEquals([r.tamanhos, r.sobraCt, r.motivoSobra], [[6], 400, null]);
});
