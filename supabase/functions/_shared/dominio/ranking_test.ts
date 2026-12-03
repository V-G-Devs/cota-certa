import { assertEquals, assertNotEquals, assertRejects } from "jsr:@std/assert@1";
import vetores from "../../../../vetores/ranking.json" with { type: "json" };
import { chaveDesempate, contarVotos, ordenarRanking } from "./ranking.ts";
import { ErroDominio } from "./erros.ts";

const SEMENTE = "0000000000000000000000000000000000000000000000000000000000000001";
const SUGESTOES = [
  [4, 10, 17, 23, 41, 58],
  [10, 17, 23, 30, 41, 55],
  [10, 17, 44, 51, 58, 60],
  [3, 10, 23],
];

Deno.test("chave de desempate da dezena 10", async () => {
  assertEquals(
    await chaveDesempate(SEMENTE, 10),
    "ba0f27fdb528424278d8170e74622fe386eab93fcb1244955443a2fcffad0b9c",
  );
});

Deno.test("contagem: um voto por participante por dezena, ordem de transporte", () => {
  assertEquals(contarVotos(SUGESTOES).slice(0, 3), [
    { dezena: 10, votos: 4 },
    { dezena: 17, votos: 3 },
    { dezena: 23, votos: 3 },
  ]);
  // duplicata dentro da mesma sugestão conta só um voto por participante
  assertEquals(contarVotos([[10, 10, 20], [10]]), [
    { dezena: 10, votos: 2 },
    { dezena: 20, votos: 1 },
  ]);
});

Deno.test("RF5: ordem com empates resolvidos pela semente", async () => {
  assertEquals(
    await ordenarRanking(contarVotos(SUGESTOES), SEMENTE),
    [10, 17, 23, 58, 41, 60, 30, 51, 3, 44, 55, 4],
  );
  // outra semente altera a ordem nos empates, preservando as faixas de votos
  const outra = await ordenarRanking(contarVotos(SUGESTOES), "f".repeat(64));
  assertEquals(outra[0], 10);
  assertNotEquals(outra, [10, 17, 23, 58, 41, 60, 30, 51, 3, 44, 55, 4]);
});

Deno.test("RF5: vetores compartilhados TS ↔ Dart", async () => {
  for (const v of vetores) {
    assertEquals(await ordenarRanking(contarVotos(v.sugestoes), v.semente), v.ordem);
  }
});

Deno.test("sem sugestões", async () => {
  assertEquals(await ordenarRanking([], SEMENTE), []);
});

Deno.test("semente inválida", async () => {
  const e1 = await assertRejects(() => ordenarRanking([], "xyz"), ErroDominio);
  assertEquals(e1.codigo, "semente_invalida");
  const e2 = await assertRejects(
    () => chaveDesempate(SEMENTE.toUpperCase().replace("0", "A"), 10),
    ErroDominio,
  );
  assertEquals(e2.codigo, "semente_invalida");
});
