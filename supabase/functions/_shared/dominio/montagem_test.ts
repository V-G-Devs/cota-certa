import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1";
import vetores from "../../../../vetores/montagem.json" with { type: "json" };
import {
  dezenasEmComum,
  type EntradaMontagem,
  type ListaMontada,
  montarJogos,
} from "./montagem.ts";
import { gerarSurpresinha } from "./semente.ts";
import { ErroDominio } from "./erros.ts";

const semente = vetores.sementeHex;

async function conferirRegras(l: ListaMontada, orcamentoCt: number, universo = 60) {
  assertEquals(l.custoCt + l.sobraCt, orcamentoCt);
  assertEquals(l.jogos.reduce((s, j) => s + j.custoCt, 0), l.custoCt);
  for (let i = 0; i < l.jogos.length; i++) {
    for (let k = i + 1; k < l.jogos.length; k++) {
      assert(
        dezenasEmComum(l.jogos[i].dezenas, l.jogos[k].dezenas) < 6,
        `jogos ${i + 1} e ${k + 1}`,
      );
    }
  }
  for (const j of l.jogos.filter((j) => j.origem === "surpresinha")) {
    assertEquals(
      (await gerarSurpresinha(semente, j.contexto!, 1, universo, j.dezenas.length))[0],
      j.dezenas,
    );
  }
  if (l.situacao === "ok") assert(l.jogos.length > 0, "lista vazia nunca é ok");
}

const entradaDe = (e: unknown, extra: Partial<EntradaMontagem> = {}) =>
  ({ ...(e as object), sementeHex: semente, ...extra }) as EntradaMontagem;

const codigoDe = async (e: EntradaMontagem) =>
  (await assertRejects(() => montarJogos(e), ErroDominio)).codigo;

for (const c of vetores.listas) {
  Deno.test(`montagem: ${c.nome}`, async () => {
    const l = await montarJogos(entradaDe(c.entrada));
    assertEquals(
      {
        jogos: l.jogos,
        custoCt: l.custoCt,
        sobraCt: l.sobraCt,
        situacao: l.situacao,
        dezenasRankingUsadas: l.dezenasRankingUsadas,
        violacoes: l.violacoes,
      },
      c.esperado as unknown,
    );
    assertEquals([l.algoritmo, l.formato], ["montagem-v1", c.entrada.formato]);
    await conferirRegras(l, c.entrada.orcamentoCt);
  });
}

for (const c of vetores.composicao) {
  Deno.test(`montagem completa: ${c.nome}`, async () => {
    const l = await montarJogos(
      entradaDe(c.entrada, { modoNumeros: "surpresinha", ranking: [], jogosManuais: [] }),
    );
    assertEquals(
      [l.custoCt, l.sobraCt, l.situacao, l.motivoSobra],
      [c.esperado.custoCt, c.esperado.sobraCt, c.esperado.situacao, c.esperado.motivoSobra],
    );
    await conferirRegras(l, c.entrada.orcamentoCt);
  });
}

Deno.test("mesma entrada, mesma lista (remontagem em finalizar_conciliacao)", async () => {
  const e = entradaDe(vetores.listas[1].entrada);
  assertEquals(await montarJogos(e), await montarJogos(e));
});

Deno.test("ranking com dezena 61 é recusado", async () => {
  assertEquals(
    await codigoDe(entradaDe(vetores.listas[1].entrada, { ranking: [61] })),
    "dezenas_invalidas",
  );
});

Deno.test("ranking com dezena repetida é recusado", async () => {
  assertEquals(
    await codigoDe(entradaDe(vetores.listas[1].entrada, { ranking: [1, 2, 1] })),
    "dezenas_invalidas",
  );
});

Deno.test("Review Focus 5: orçamento 500 com base 600 dá zero jogos e orcamento_insuficiente", async () => {
  for (const modoNumeros of ["sugestoes", "surpresinha", "manual"] as const) {
    const l = await montarJogos(
      entradaDe(vetores.listas[0].entrada, { modoNumeros, orcamentoCt: 500 }),
    );
    assertEquals([l.jogos, l.custoCt, l.sobraCt, l.situacao], [
      [],
      0,
      500,
      "orcamento_insuficiente",
    ]);
  }
});

Deno.test("Review Focus 5: orçamento negativo é erro orcamento_negativo em todos os modos", async () => {
  for (const modoNumeros of ["sugestoes", "surpresinha", "manual"] as const) {
    assertEquals(
      await codigoDe(entradaDe(vetores.listas[0].entrada, { modoNumeros, orcamentoCt: -1 })),
      "orcamento_negativo",
    );
  }
});

Deno.test("sem combinações: universo de 6 só comporta um jogo de 6", async () => {
  assertEquals(
    await codigoDe(entradaDe(vetores.listas[0].entrada, { orcamentoCt: 1200, universo: 6 })),
    "sem_combinacoes",
  );
});

Deno.test("fatia do ranking que repete 6 dezenas de um jogo anterior vira surpresinha", async () => {
  // Equilibrado 34.800: [8, 6 x 30]. O ranking tem 7 dezenas (< 8), então o jogo 1 é surpresinha;
  // o ranking é feito de 6 dezenas desse jogo + 1, e a fatia do jogo 2 repetiria 6 dezenas.
  const [jogo1] = await gerarSurpresinha(semente, "jogo-1-0", 1, 60, 8);
  const extra = [1, 2, 3, 4, 5, 6, 7].find((d) => !jogo1.includes(d))!;
  const e = entradaDe(vetores.listas[1].entrada, {
    formato: "equilibrado",
    orcamentoCt: 34_800,
    ranking: [...jogo1.slice(0, 6), extra],
  });
  const l = await montarJogos(e);
  assertEquals(l.jogos[0].dezenas, jogo1);
  assertEquals(l.jogos[1].origem, "surpresinha");
  await conferirRegras(l, 34_800);
});

Deno.test("manual completa a sobra respeitando a capacidade do canal", async () => {
  const l = await montarJogos(
    entradaDe(vetores.listas[3].entrada, { orcamentoCt: 12_000, maxJogos: 3 }),
  );
  assertEquals(l.jogos.map((j) => j.origem), ["manual", "manual", "surpresinha"]);
  assertEquals([l.custoCt, l.sobraCt, l.motivoSobra], [9_000, 3_000, "capacidade_canal"]);
});

Deno.test("manual recusa dezena fora do universo e jogo acima de maxDezenas", async () => {
  const base = vetores.listas[3].entrada;
  const l1 = await montarJogos(entradaDe(base, { jogosManuais: [[1, 2, 3, 4, 5, 61]] }));
  assertEquals(l1.situacao, "jogo_invalido");
  const l2 = await montarJogos(entradaDe(base, { maxDezenas: 6 }));
  assertEquals([l2.situacao, l2.jogos], ["jogo_invalido", []]);
});

Deno.test("revisão final: maxJogos inválido no manual e modo desconhecido são recusados", async () => {
  const base = vetores.listas[3].entrada;
  assertEquals(await codigoDe(entradaDe(base, { maxJogos: 1.5 })), "parametro_invalido");
  assertEquals(await codigoDe(entradaDe(base, { maxJogos: -1 })), "parametro_invalido");
  assertEquals(
    await codigoDe(entradaDe(base, { modoNumeros: "foo" as EntradaMontagem["modoNumeros"] })),
    "parametro_invalido",
  );
});

Deno.test("dezenas em comum", () => {
  assertEquals(dezenasEmComum([1, 2, 3, 4, 5, 6], [6, 5, 4, 3, 2, 1]), 6);
  assertEquals(dezenasEmComum([1, 2, 3, 4, 5, 6, 7], [1, 2, 3, 4, 5, 8]), 5);
  assertEquals(dezenasEmComum([1, 2], [3, 4]), 0);
});
