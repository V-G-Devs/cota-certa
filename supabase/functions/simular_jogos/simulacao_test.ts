import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { simularJogos } from "./simulacao.ts";

const base = { precoBaseCt: 600, formato: "so6" as const, maxDezenas: 15 };

Deno.test("40 cotas de 2.500: 166 jogos, custo 99.600, sobra 400", async () => {
  const r = await simularJogos({ ...base, cotaCt: 2500, totalCotas: 40, ocupacaoPct: 100 });
  assertEquals([r.arrecadacaoCt, r.jogos, r.custoCt, r.sobraCt, r.suficiente], [
    100000,
    166,
    99600,
    400,
    true,
  ]);
  assertEquals(r.porTamanho, { "6": 166 });
});

Deno.test("ocupação de 90% (36 cotas): 150 jogos, 90.000, sobra 0", async () => {
  const r = await simularJogos({ ...base, cotaCt: 2500, totalCotas: 40, ocupacaoPct: 90 });
  assertEquals([r.jogos, r.custoCt, r.sobraCt], [150, 90000, 0]);
});

Deno.test("500 de orçamento não compra jogo", async () => {
  const r = await simularJogos({ ...base, cotaCt: 500, totalCotas: 1, ocupacaoPct: 100 });
  assertEquals([r.jogos, r.sobraCt, r.suficiente], [0, 500, false]);
});

Deno.test("equilibrado com 90.000: 2 jogos de 8 e 94 de 6 (canvas E02)", async () => {
  const r = await simularJogos({
    ...base,
    formato: "equilibrado",
    cotaCt: 2500,
    totalCotas: 40,
    ocupacaoPct: 90,
  });
  assertEquals([r.porTamanho, r.jogos, r.custoCt, r.sobraCt], [{ "8": 2, "6": 94 }, 96, 90000, 0]);
});

Deno.test("concentrado com 90.000: um de 9, um de 8 e 38 de 6 (canvas E02)", async () => {
  const r = await simularJogos({
    ...base,
    formato: "concentrado",
    cotaCt: 2500,
    totalCotas: 40,
    ocupacaoPct: 90,
  });
  assertEquals([r.porTamanho, r.jogos, r.custoCt, r.sobraCt], [
    { "9": 1, "8": 1, "6": 38 },
    40,
    90000,
    0,
  ]);
});

Deno.test("ocupação fora de 1..100 é recusada", async () => {
  await assertRejects(
    () => simularJogos({ ...base, cotaCt: 2500, totalCotas: 40, ocupacaoPct: 0 }),
    Error,
    "ocupacao_invalida",
  );
  await assertRejects(
    () => simularJogos({ ...base, cotaCt: 2500, totalCotas: 40, ocupacaoPct: 101 }),
    Error,
    "ocupacao_invalida",
  );
});
