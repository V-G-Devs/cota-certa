// Fumaça do domínio: importa todos os módulos e roda um caso de ponta a ponta, rápido.
import { assertEquals } from "jsr:@std/assert@1";
import { VERSOES } from "./versao.ts";
import { ErroDominio } from "./erros.ts";
import { distribuirMaiorResto } from "./maior_resto.ts";
import { canonicalizar } from "./jcs.ts";
import { sha256Hex } from "./hash.ts";
import { calcularSelo } from "./selo.ts";
import { calcularEntradaHash, compromissoSemente } from "./semente.ts";
import { montarJogos } from "./montagem.ts";
import { contarVotos, ordenarRanking } from "./ranking.ts";
import { conferirLista } from "./conferencia.ts";
import { ratearLiquido } from "./rateio.ts";

Deno.test("fumaça: montagem → selo → conferência → rateio", async () => {
  const semente = "0".repeat(64);
  const bolaoId = "00000000-0000-0000-0000-000000000001";
  const compromissoHex = await compromissoSemente(bolaoId, semente);
  await calcularEntradaHash({
    compromissoHex,
    formato: "so6",
    modoNumeros: "surpresinha",
    ranking: [],
  });
  const lista = await montarJogos({
    formato: "so6",
    modoNumeros: "surpresinha",
    orcamentoCt: 1800,
    precoBaseCt: 600,
    maxDezenas: 15,
    sementeHex: semente,
    ranking: [],
    jogosManuais: [],
  });
  assertEquals([lista.situacao, lista.jogos.length, lista.sobraCt], ["ok", 3, 0]);
  const selo = await calcularSelo({
    bolaoId,
    concurso: 1,
    configVersao: 1,
    formato: "so6",
    seladaEm: "2026-12-30T23:04:00Z",
    jogos: lista.jogos,
  });
  assertEquals(await sha256Hex(selo.canonico), selo.hashHex);
  assertEquals(selo.canonico.endsWith(`"v":"${VERSOES.lista}"}`), true);
  const conf = conferirLista(
    lista.jogos.map((j) => ({ ...j, registrado: true })),
    lista.jogos[0].dezenas,
  );
  assertEquals(conf.totais.sena, 1);
  const rateio = ratearLiquido(100, [
    { numero: 1, peso: 1, titularId: "a" },
    { numero: 2, peso: 1, titularId: "b" },
  ]);
  assertEquals(rateio.parcelas.map((p) => p.valorCt), [50, 50]);
  assertEquals(distribuirMaiorResto(10, [1, 1, 1], [1, 2, 3]), [4, 3, 3]);
  assertEquals(canonicalizar({ b: 1, a: 2 }), '{"a":2,"b":1}');
  assertEquals(await ordenarRanking(contarVotos([[10, 20], [10]]), semente), [10, 20]);
  assertEquals(new ErroDominio("x").codigo, "x");
});
