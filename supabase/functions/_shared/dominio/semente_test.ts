import { assertEquals, assertNotEquals, assertRejects } from "jsr:@std/assert@1";
import vetores from "../../../../vetores/semente.json" with { type: "json" };
import {
  calcularEntradaHash,
  compromissoSemente,
  type EntradaFechamento,
  gerarSurpresinha,
} from "./semente.ts";
import { canonicalizar } from "./jcs.ts";
import { sha256Hex } from "./hash.ts";
import { ErroDominio } from "./erros.ts";

const semente = vetores.surpresinha[0].entrada.sementeHex;
const entradaBase = vetores.entradaHash[0].entrada as EntradaFechamento;

for (const c of vetores.compromisso) {
  Deno.test(`compromisso: ${c.nome}`, async () => {
    assertEquals(
      canonicalizar(["semente-v1", c.entrada.bolaoId, c.entrada.sementeHex]),
      c.canonico,
    );
    assertEquals(await compromissoSemente(c.entrada.bolaoId, c.entrada.sementeHex), c.esperado);
    assertEquals(
      await compromissoSemente(c.entrada.bolaoId.toUpperCase(), c.entrada.sementeHex),
      c.esperado,
    );
  });
}

for (const c of vetores.entradaHash) {
  Deno.test(`entrada: ${c.nome}`, async () => {
    assertEquals(await calcularEntradaHash(c.entrada as EntradaFechamento), c.esperado);
    assertEquals(await sha256Hex(c.canonico), c.esperado);
  });
}

Deno.test("primeiro bloco do fluxo de bytes", async () => {
  assertEquals(await sha256Hex(vetores.primeiroBloco.entrada), vetores.primeiroBloco.sha256);
});

for (const c of vetores.surpresinha) {
  Deno.test(`surpresinha: ${c.nome}`, async () => {
    const e = c.entrada as {
      sementeHex: string;
      contexto: string;
      quantidade: number;
      universo?: number;
      dezenas?: number;
    };
    assertEquals(
      await gerarSurpresinha(
        e.sementeHex,
        e.contexto,
        e.quantidade,
        e.universo ?? 60,
        e.dezenas ?? 6,
      ),
      c.esperado,
    );
  });
}

Deno.test("mesma semente e contexto reproduzem; semente alterada muda", async () => {
  assertEquals(await gerarSurpresinha(semente, "x", 5), await gerarSurpresinha(semente, "x", 5));
  assertNotEquals(
    await gerarSurpresinha(semente, "x", 5),
    await gerarSurpresinha("f".repeat(64), "x", 5),
  );
});

for (const c of vetores.invalidos) {
  Deno.test(`semente recusa: ${c.nome}`, async () => {
    const e = await assertRejects(
      () => gerarSurpresinha(c.entrada.sementeHex, "x", 1),
      ErroDominio,
    );
    assertEquals(e.codigo, c.erro);
  });
}

Deno.test("semente em maiúsculas é recusada (o compromisso usa hex minúsculo)", async () => {
  const e = await assertRejects(
    () => gerarSurpresinha(semente.toUpperCase().replace("0", "A"), "x", 1),
    ErroDominio,
  );
  assertEquals(e.codigo, "semente_invalida");
  const e2 = await assertRejects(
    () => compromissoSemente("00000000-0000-0000-0000-000000000001", "abc"),
    ErroDominio,
  );
  assertEquals(e2.codigo, "semente_invalida");
});

Deno.test("surpresinha recusa parâmetros fora da faixa", async () => {
  const codigo = async (f: () => Promise<unknown>) => (await assertRejects(f, ErroDominio)).codigo;
  assertEquals(await codigo(() => gerarSurpresinha(semente, "x", -1)), "parametro_invalido");
  assertEquals(await codigo(() => gerarSurpresinha(semente, "x", 1.5)), "parametro_invalido");
  assertEquals(await codigo(() => gerarSurpresinha(semente, "x", 1, 0)), "parametro_invalido");
  assertEquals(await codigo(() => gerarSurpresinha(semente, "x", 1, 256)), "parametro_invalido");
  assertEquals(await codigo(() => gerarSurpresinha(semente, "x", 1, 60, 0)), "parametro_invalido");
  assertEquals(await codigo(() => gerarSurpresinha(semente, "x", 1, 60, 61)), "parametro_invalido");
});

Deno.test("surpresinha com quantidade zero devolve lista vazia; universo = dezenas usa todas", async () => {
  assertEquals(await gerarSurpresinha(semente, "x", 0), []);
  assertEquals(await gerarSurpresinha(semente, "x", 1, 6, 6), [[1, 2, 3, 4, 5, 6]]);
});

Deno.test("entrada do fechamento recusa dezena inválida, repetida e votos < 1", async () => {
  const codigo = async (ranking: [number, number][]) =>
    (await assertRejects(() => calcularEntradaHash({ ...entradaBase, ranking }), ErroDominio))
      .codigo;
  assertEquals(await codigo([[61, 1]]), "entrada_invalida");
  assertEquals(await codigo([[0, 1]]), "entrada_invalida");
  assertEquals(await codigo([[6, 1], [6, 2]]), "entrada_invalida");
  assertEquals(await codigo([[6, 0]]), "entrada_invalida");
  assertEquals(await codigo([[6, 1.5]]), "entrada_invalida");
});

Deno.test("entrada do fechamento não altera o ranking recebido", async () => {
  const entrada = structuredClone(vetores.entradaHash[1].entrada) as EntradaFechamento;
  await calcularEntradaHash(entrada);
  assertEquals(entrada.ranking, vetores.entradaHash[1].entrada.ranking);
});
