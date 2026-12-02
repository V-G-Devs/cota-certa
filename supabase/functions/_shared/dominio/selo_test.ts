import { assertEquals, assertNotEquals, assertRejects } from "jsr:@std/assert@1";
import vetores from "../../../../vetores/selo.json" with { type: "json" };
import { calcularSelo, type ListaParaSelo, paraUtcSelo } from "./selo.ts";
import { ErroDominio } from "./erros.ts";

const base: ListaParaSelo = vetores.casos[0].entrada;

const codigoDe = async (lista: ListaParaSelo) =>
  (await assertRejects(() => calcularSelo(lista), ErroDominio)).codigo;

for (const c of vetores.casos) {
  Deno.test(`selo: ${c.nome}`, async () => {
    assertEquals(await calcularSelo(c.entrada), c.esperado);
  });
}

Deno.test("trocar a ordem de dois jogos muda o hash", async () => {
  const trocada = {
    ...base,
    jogos: [{ ...base.jogos[1], ordem: 1 }, { ...base.jogos[0], ordem: 2 }],
  };
  assertNotEquals((await calcularSelo(trocada)).hashHex, vetores.casos[0].esperado.hashHex);
});

Deno.test("horário do selo em UTC sem milissegundos", () => {
  assertEquals(paraUtcSelo(new Date("2026-12-30T20:04:00.789-03:00")), "2026-12-30T23:04:00Z");
});

Deno.test("selo recusa lista inválida e data fora do formato", async () => {
  assertEquals(await codigoDe({ ...base, jogos: [] }), "lista_invalida");
  assertEquals(
    await codigoDe({ ...base, jogos: [{ ordem: 1, dezenas: [1, 1, 2, 3, 4, 5], custoCt: 600 }] }),
    "lista_invalida",
  );
  assertEquals(await codigoDe({ ...base, seladaEm: "2026-12-30 20:04" }), "data_invalida");
});

Deno.test("selo recusa ordem repetida, dezena fora de 1–60 e custo não inteiro", async () => {
  const j = base.jogos[0];
  assertEquals(
    await codigoDe({ ...base, jogos: [j, { ...base.jogos[1], ordem: 1 }] }),
    "lista_invalida",
  );
  assertEquals(
    await codigoDe({ ...base, jogos: [{ ...j, dezenas: [0, 10, 17, 23, 41, 58] }] }),
    "lista_invalida",
  );
  assertEquals(
    await codigoDe({ ...base, jogos: [{ ...j, dezenas: [6, 10, 17, 23, 41, 61] }] }),
    "lista_invalida",
  );
  assertEquals(await codigoDe({ ...base, jogos: [{ ...j, custoCt: 600.5 }] }), "lista_invalida");
  assertEquals(await codigoDe({ ...base, seladaEm: "2026-12-30T23:04:00.000Z" }), "data_invalida");
});

Deno.test("Review Focus 2: UUID em maiúsculas e dezenas fora de ordem não mudam canônico nem hash", async () => {
  const id = "a1b2c3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d";
  const minusculo = await calcularSelo({ ...base, bolaoId: id });
  const maiusculo = await calcularSelo({
    ...base,
    bolaoId: id.toUpperCase(),
    jogos: base.jogos.map((j) => ({ ...j, dezenas: [...j.dezenas].reverse() })),
  });
  assertEquals(maiusculo, minusculo);
  assertEquals(minusculo.canonico.includes(`"bolao_id":"${id}"`), true);
});

Deno.test("calcularSelo não altera a lista recebida", async () => {
  const lista = structuredClone(vetores.casos[1].entrada);
  await calcularSelo(lista);
  assertEquals(lista, vetores.casos[1].entrada);
});
