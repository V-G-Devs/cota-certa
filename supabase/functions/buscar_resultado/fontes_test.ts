import { assertEquals } from "jsr:@std/assert@1";
import { decidir, lerCaixa, lerComunitaria, reaisParaCentavos } from "./fontes.ts";

const caixa = JSON.parse(
  await Deno.readTextFile(new URL("./fixtures/caixa_megasena.json", import.meta.url)),
);
const comunitaria = JSON.parse(
  await Deno.readTextFile(new URL("./fixtures/comunitaria_megasena.json", import.meta.url)),
);
const caixaSemRateio = JSON.parse(
  await Deno.readTextFile(new URL("./fixtures/caixa_sem_rateio.json", import.meta.url)),
);

Deno.test("reaisParaCentavos nao perde centavo", () => {
  assertEquals(reaisParaCentavos(1234.56), 123456);
  assertEquals(reaisParaCentavos("0.1"), 10);
  assertEquals(reaisParaCentavos(588_891_021.48), 58_889_102_148);
  assertEquals(reaisParaCentavos(0), 0);
});

Deno.test("lerCaixa normaliza dezenas e faixas", () => {
  const r = lerCaixa(caixa, 2950)!;
  assertEquals(r.dezenas, [4, 10, 17, 29, 44, 55]);
  assertEquals(r.faixas.sena, { ganhadores: 2, valor_ct: 29_444_551_074, base: "bruto" });
  assertEquals(r.faixas.quina?.base, "bruto");
  assertEquals(r.faixas.quadra?.valor_ct, 102540);
});

Deno.test("lerCaixa recusa concurso errado, dezenas invalidas e formato mudado", () => {
  assertEquals(lerCaixa(caixa, 2951), null);
  assertEquals(lerCaixa({ numero: 2950, dezenas: "x" }, 2950), null);
  assertEquals(
    lerCaixa({ numero: 2950, listaDezenas: ["04", "04", "10", "17", "29", "44"] }, 2950),
    null,
  );
  assertEquals(
    lerCaixa({ numero: 2950, listaDezenas: ["00", "10", "17", "29", "44", "55"] }, 2950),
    null,
  );
});

Deno.test("lerCaixa aceita resultado sem rateio ainda publicado", () => {
  const r = lerCaixa(caixaSemRateio, 2950)!;
  assertEquals(r.dezenas, [4, 10, 17, 29, 44, 55]);
  assertEquals(r.faixas, {});
});

Deno.test("lerComunitaria normaliza dezenas e faixas e recusa formato inesperado", () => {
  const r = lerComunitaria(comunitaria, 2950)!;
  assertEquals(r.dezenas, [4, 10, 17, 29, 44, 55]);
  assertEquals(r.faixas.quina, { ganhadores: 1240, valor_ct: 5_123_456, base: "bruto" });
  assertEquals(lerComunitaria(comunitaria, 2951), null);
  assertEquals(lerComunitaria({ concurso: 2950, dezenas: ["99"] }, 2950), null);
});

Deno.test("decidir: divergencia alerta, ausencia alerta, uma fonte propoe", () => {
  const a = lerCaixa(caixa, 2950)!;
  const c = lerComunitaria(comunitaria, 2950)!;
  const b = { ...a, dezenas: [1, 2, 3, 4, 5, 6] };
  assertEquals(decidir(a, c), { acao: "propor", origem: "api_caixa", resultado: a });
  assertEquals(decidir(a, b), { acao: "alertar", motivo: "fontes_divergentes" });
  assertEquals(decidir(null, null), { acao: "alertar", motivo: "sem_resultado_api" });
  assertEquals(decidir(null, a), { acao: "propor", origem: "api_comunitaria", resultado: a });
});
