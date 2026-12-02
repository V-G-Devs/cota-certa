import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import vetores from "../../../../vetores/conferencia.json" with { type: "json" };
import { conferirJogo, conferirLista, contagensPorFaixa } from "./conferencia.ts";
import { ErroDominio } from "./erros.ts";

type Faixa = "sena" | "quina" | "quadra" | null;
const codigo = (f: () => unknown) => assertThrows(f, ErroDominio).codigo;
const SEIS = [1, 2, 3, 4, 5, 6];

for (const c of vetores.jogos) {
  Deno.test(`conferência: ${c.nome}`, () => {
    assertEquals(conferirJogo(c.dezenas, c.sorteadas), {
      acertos: c.esperado.acertos,
      faixa: c.esperado.faixa as Faixa,
    });
    assertEquals(contagensPorFaixa(c.dezenas.length, c.esperado.acertos), c.esperado.contagens);
  });
}

Deno.test(`conferência da lista: ${vetores.lista.nome}`, () => {
  const r = conferirLista(vetores.lista.jogos, vetores.lista.sorteadas);
  assertEquals({ totais: r.totais, teriaAcertado: r.teriaAcertado }, vetores.lista.esperado);
  assertEquals(r.jogos.map((j) => j.valeParaPremio), [true, false, true]);
  assertEquals(r.jogos.map((j) => [j.ordem, j.acertos]), [[5, 5], [6, 5], [7, 5]]);
  assertEquals(r.jogos[2].contagens, { sena: 0, quina: 3, quadra: 15 });
});

for (const c of vetores.invalidos) {
  Deno.test(`conferência recusa: ${c.nome}`, () => {
    assertEquals(codigo(() => conferirJogo(c.dezenas, c.sorteadas)), c.erro);
  });
}

Deno.test("conferência recusa jogo com menos de 6 dezenas e sorteadas repetidas", () => {
  assertEquals(
    codigo(() => conferirJogo([1, 2, 3, 4, 5], [1, 2, 3, 4, 5, 6])),
    "dezenas_invalidas",
  );
  assertEquals(
    codigo(() => conferirJogo([1, 2, 3, 4, 5, 6], [1, 1, 3, 4, 5, 6])),
    "dezenas_invalidas",
  );
  assertEquals(
    codigo(() =>
      conferirLista([{ ordem: 1, dezenas: [0, 2, 3, 4, 5, 6], registrado: true }], SEIS)
    ),
    "dezenas_invalidas",
  );
});

Deno.test("contagens de jogo de 15 com 6 acertos", () => {
  // C(6,6)·C(9,0)=1; C(6,5)·C(9,1)=54; C(6,4)·C(9,2)=540
  assertEquals(contagensPorFaixa(15, 6), { sena: 1, quina: 54, quadra: 540 });
});

Deno.test("lista vazia confere com zeros", () => {
  const zero = { sena: 0, quina: 0, quadra: 0 };
  assertEquals(conferirLista([], [4, 10, 17, 29, 44, 55]), {
    jogos: [],
    totais: zero,
    teriaAcertado: zero,
  });
});
