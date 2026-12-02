import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import vetores from "../../../../vetores/rateio.json" with { type: "json" };
import { type CotaRateio, estimarRateio, ratearLiquido, type RateioCalculado } from "./rateio.ts";
import { ErroDominio } from "./erros.ts";

type Entrada = {
  brutoCt?: number;
  aliquotaBp?: number;
  liquidoCt?: number;
  cotasPadrao?: number;
  cotas?: CotaRateio[];
};
type Caso = { funcao: string; entrada: Entrada };

const cotasPadrao = (n: number): CotaRateio[] =>
  Array.from({ length: n }, (_, i) => ({
    numero: i + 1,
    peso: 1,
    titularId: `t${String(i + 1).padStart(2, "0")}`,
  }));
const expandir = (f: { de: number; ate: number; valorCt: number }[]) =>
  f.flatMap((x) => Array.from({ length: x.ate - x.de + 1 }, () => x.valorCt));
const calcular = (c: Caso): RateioCalculado => {
  const cotas = c.entrada.cotas ?? cotasPadrao(c.entrada.cotasPadrao!);
  return c.funcao === "estimarRateio"
    ? estimarRateio(c.entrada.brutoCt!, c.entrada.aliquotaBp!, cotas)
    : ratearLiquido(c.entrada.liquidoCt!, cotas);
};
const codigo = (f: () => unknown) => assertThrows(f, ErroDominio).codigo;
const soma = (xs: { valorCt: number }[]) => xs.reduce((s, p) => s + p.valorCt, 0);

for (const c of vetores.casos) {
  Deno.test(`rateio: ${c.nome}`, () => {
    const r = calcular(c);
    const e = c.esperado as typeof c.esperado & {
      faixas?: { de: number; ate: number; valorCt: number }[];
      parcelas?: unknown;
      porTitular?: unknown;
    };
    assertEquals(
      [r.estimativa, r.brutoCt, r.irCt, r.liquidoCt],
      [e.estimativa, e.brutoCt, e.irCt, e.liquidoCt],
    );
    if (e.faixas) assertEquals(r.parcelas.map((p) => p.valorCt), expandir(e.faixas));
    if (e.parcelas) assertEquals(r.parcelas, e.parcelas);
    if (e.porTitular) assertEquals(r.porTitular, e.porTitular);
    assertEquals(soma(r.parcelas), r.liquidoCt);
    assertEquals(soma(r.porTitular), r.liquidoCt);
  });
}

for (const c of vetores.invalidos) {
  Deno.test(`rateio recusa: ${c.nome}`, () => {
    assertEquals(codigo(() => calcular(c)), c.erro);
  });
}

Deno.test("Review Focus 4: R$ 600 milhões (60.000.000.001 ct) em 36 cotas sem perder centavo", () => {
  const r = ratearLiquido(60_000_000_001, cotasPadrao(36));
  assertEquals(soma(r.parcelas), 60_000_000_001);
  assertEquals(r.parcelas.filter((p) => p.valorCt === 1_666_666_667).length, 25);
  assertEquals(r.parcelas.filter((p) => p.valorCt === 1_666_666_666).length, 11);
  const est = estimarRateio(Number.MAX_SAFE_INTEGER, 3000, cotasPadrao(36));
  assertEquals(est.irCt! + est.liquidoCt, Number.MAX_SAFE_INTEGER);
  assertEquals(soma(est.parcelas), est.liquidoCt);
});

Deno.test("rateio com pesos diferentes e titular por cota", () => {
  const r = ratearLiquido(1000, [
    { numero: 2, peso: 2, titularId: "b" },
    { numero: 1, peso: 1, titularId: "a" },
  ]);
  assertEquals(r.parcelas, [
    { numero: 1, valorCt: 333, ordemResto: 2 },
    { numero: 2, valorCt: 667, ordemResto: 1 },
  ]);
  assertEquals(r.porTitular, [{ titularId: "a", valorCt: 333 }, { titularId: "b", valorCt: 667 }]);
});

Deno.test("rateio recusa bruto negativo, alíquota negativa ou decimal, pesos e números inválidos", () => {
  assertEquals(codigo(() => estimarRateio(-1, 0, cotasPadrao(2))), "total_invalido");
  assertEquals(codigo(() => estimarRateio(100, -1, cotasPadrao(2))), "aliquota_invalida");
  assertEquals(codigo(() => estimarRateio(100, 27.5, cotasPadrao(2))), "aliquota_invalida");
  assertEquals(
    codigo(() => ratearLiquido(100, [{ numero: 1, peso: 0, titularId: "a" }])),
    "pesos_invalidos",
  );
  assertEquals(codigo(() => ratearLiquido(1.5, cotasPadrao(2))), "total_invalido");
  assertEquals(
    codigo(() =>
      ratearLiquido(100, [{ numero: 1, peso: 1, titularId: "a" }, {
        numero: 1,
        peso: 1,
        titularId: "b",
      }])
    ),
    "entrada_invalida",
  );
  assertEquals(codigo(() => estimarRateio(100, 0, [])), "sem_cotas_elegiveis");
});

Deno.test("estimativa com alíquota 100% dá líquido zero", () => {
  const r = estimarRateio(1000, 10000, cotasPadrao(3));
  assertEquals([r.irCt, r.liquidoCt, soma(r.parcelas)], [1000, 0, 0]);
});
