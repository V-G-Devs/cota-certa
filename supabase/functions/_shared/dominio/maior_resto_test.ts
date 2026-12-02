import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import vetores from "../../../../vetores/maior_resto.json" with { type: "json" };
import { distribuirMaiorResto, distribuirMaiorRestoDetalhado } from "./maior_resto.ts";
import { ErroDominio } from "./erros.ts";

for (const c of vetores.casos) {
  Deno.test(`maior resto: ${c.nome}`, () => {
    const r = distribuirMaiorResto(c.entrada.totalCt, c.entrada.pesos, c.entrada.desempate);
    assertEquals(r, c.esperado);
    assertEquals(r.reduce((a, b) => a + b, 0), c.entrada.totalCt);
  });
}

for (const c of vetores.invalidos) {
  Deno.test(`maior resto recusa: ${c.nome}`, () => {
    const e = assertThrows(
      () => distribuirMaiorResto(c.entrada.totalCt, c.entrada.pesos, c.entrada.desempate),
      ErroDominio,
    );
    assertEquals(e.codigo, c.erro);
  });
}

Deno.test("ordem do resto segue resto desc e número asc", () => {
  assertEquals(distribuirMaiorRestoDetalhado(100, [1, 1, 1], [3, 1, 2]).ordemResto, [3, 1, 2]);
  assertEquals(distribuirMaiorRestoDetalhado(1000, [1, 2], [1, 2]).ordemResto, [2, 1]);
});

Deno.test("Review Focus 1: desempate pelo número da cota, não pela posição no array", () => {
  // Mesmas cotas em duas ordens de array: cada número recebe o mesmo valor.
  const emOrdem = distribuirMaiorResto(100, [1, 1, 1], [1, 2, 3]);
  const foraDeOrdem = distribuirMaiorResto(100, [1, 1, 1], [3, 1, 2]);
  const porNumero = (valores: number[], numeros: number[]) =>
    Object.fromEntries(numeros.map((n, i) => [n, valores[i]]));
  assertEquals(porNumero(foraDeOrdem, [3, 1, 2]), porNumero(emOrdem, [1, 2, 3]));
  assertEquals(porNumero(foraDeOrdem, [3, 1, 2]), { 1: 34, 2: 33, 3: 33 });
});

Deno.test("maior resto recusa total não inteiro, peso negativo e lista vazia", () => {
  const codigo = (f: () => unknown) => assertThrows(f, ErroDominio).codigo;
  assertEquals(codigo(() => distribuirMaiorResto(1.5, [1], [1])), "total_invalido");
  assertEquals(codigo(() => distribuirMaiorResto(2 ** 53, [1], [1])), "total_invalido");
  assertEquals(codigo(() => distribuirMaiorResto(10, [2, -1], [1, 2])), "pesos_invalidos");
  assertEquals(codigo(() => distribuirMaiorResto(10, [0.5, 1], [1, 2])), "pesos_invalidos");
  assertEquals(codigo(() => distribuirMaiorResto(10, [], [])), "entrada_invalida");
});

Deno.test("produto total × peso acima de 2^53 não perde centavo", () => {
  const total = 60_000_000_001;
  const r = distribuirMaiorResto(total, [1_000_000, 2_000_000, 3_000_000], [1, 2, 3]);
  assertEquals(r, [10_000_000_000, 20_000_000_000, 30_000_000_001]);
  assertEquals(r.reduce((a, b) => a + b, 0), total);
});
