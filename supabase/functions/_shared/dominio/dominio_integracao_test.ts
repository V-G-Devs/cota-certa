// Integração do domínio: encadeia os módulos como F04 → F07 → F08 → F11 → F12 farão.
// entrada do fechamento → semente → montagem → selo → conferência → rateio (e devolução da sobra).
import { assert, assertEquals, assertMatch, assertNotEquals } from "jsr:@std/assert@1";
import semente from "../../../../vetores/semente.json" with { type: "json" };
import { calcularEntradaHash, compromissoSemente, gerarSurpresinha } from "./semente.ts";
import { dezenasEmComum, type EntradaMontagem, montarJogos } from "./montagem.ts";
import { calcularSelo, type ListaParaSelo, paraUtcSelo } from "./selo.ts";
import { conferirLista } from "./conferencia.ts";
import { estimarRateio, ratearLiquido } from "./rateio.ts";
import { distribuirMaiorResto } from "./maior_resto.ts";
import { canonicalizar } from "./jcs.ts";
import { sha256Hex } from "./hash.ts";

const BOLAO = "4F1C2A3B-0000-4000-8000-00000000ABCD";
const SEMENTE = semente.surpresinha[0].entrada.sementeHex;
const VOTOS: [number, number][] = [[58, 1], [10, 4], [6, 2], [41, 1], [23, 3], [17, 3], [44, 2]];
const COTAS = 36;
const ORCAMENTO = 90_000; // 36 cotas confirmadas de 2.500 (D-01)

const cotas = (n: number) =>
  Array.from({ length: n }, (_, i) => ({ numero: i + 1, peso: 1, titularId: `t${i % 7}` }));

async function fecharEMontar(formato: EntradaMontagem["formato"]) {
  // Publicação: compromisso da semente.
  const compromissoHex = await compromissoSemente(BOLAO, SEMENTE);
  // Fechamento: entrada congelada (sem a semente).
  const entradaHash = await calcularEntradaHash({
    compromissoHex,
    formato,
    modoNumeros: "sugestoes",
    ranking: VOTOS,
  });
  // F07 ordena o ranking (aqui: votos desc, dezena asc, só para o teste).
  const ranking = [...VOTOS].sort((a, b) => b[1] - a[1] || a[0] - b[0]).map(([d]) => d);
  const lista = await montarJogos({
    formato,
    modoNumeros: "sugestoes",
    orcamentoCt: ORCAMENTO,
    precoBaseCt: 600,
    maxDezenas: 15,
    sementeHex: SEMENTE,
    ranking,
    jogosManuais: [],
  });
  return { compromissoHex, entradaHash, lista };
}

function paraSelo(jogos: { ordem: number; dezenas: number[]; custoCt: number }[]): ListaParaSelo {
  return {
    bolaoId: BOLAO,
    concurso: 3100,
    configVersao: 1,
    formato: "equilibrado",
    seladaEm: paraUtcSelo(new Date("2026-12-30T20:04:00.500-03:00")),
    jogos: jogos.map(({ ordem, dezenas, custoCt }) => ({ ordem, dezenas, custoCt })),
  };
}

Deno.test("integração: fechamento → montagem → selo → conferência → rateio fecham exato", async () => {
  const { compromissoHex, entradaHash, lista } = await fecharEMontar("equilibrado");

  // Compromisso e entrada: hex de 64; a entrada não muda com a ordem dos votos.
  assertMatch(compromissoHex, /^[0-9a-f]{64}$/);
  assertEquals(
    entradaHash,
    await calcularEntradaHash({
      compromissoHex,
      formato: "equilibrado",
      modoNumeros: "sugestoes",
      ranking: [...VOTOS].reverse(),
    }),
  );

  // Montagem: dinheiro fecha, sem repetição, jogos grandes primeiro, surpresinha refazível.
  assertEquals(lista.situacao, "ok");
  assertEquals(lista.custoCt + lista.sobraCt, ORCAMENTO);
  assertEquals(lista.jogos.reduce((s, j) => s + j.custoCt, 0), lista.custoCt);
  assertEquals(lista.jogos.map((j) => j.dezenas.length).slice(0, 2), [8, 8]);
  // 7 sugestões não enchem um jogo de 8; o primeiro jogo de 6 (ordem 3) leva a fatia do ranking.
  assertEquals(lista.dezenasRankingUsadas, 6);
  assertEquals(lista.jogos[2].origem, "ranking");
  assertEquals(lista.jogos[2].dezenas, [6, 10, 17, 23, 41, 44]); // 10,17,23,6,44,41
  for (let i = 0; i < lista.jogos.length; i++) {
    for (let k = i + 1; k < lista.jogos.length; k++) {
      assert(dezenasEmComum(lista.jogos[i].dezenas, lista.jogos[k].dezenas) < 6);
    }
  }
  for (const j of lista.jogos.filter((j) => j.origem === "surpresinha")) {
    const [refeito] = await gerarSurpresinha(SEMENTE, j.contexto!, 1, 60, j.dezenas.length);
    assertEquals(refeito, j.dezenas);
  }

  // Selo: hash do canônico, código XXXX-XXXX; remontagem com a mesma semente dá o mesmo selo.
  const selo = await calcularSelo(paraSelo(lista.jogos));
  assertEquals(await sha256Hex(selo.canonico), selo.hashHex);
  assertEquals(
    selo.codigoPublico,
    `${selo.hashHex.slice(0, 4)}-${selo.hashHex.slice(4, 8)}`.toUpperCase(),
  );
  assert(selo.canonico.includes(`"bolao_id":"${BOLAO.toLowerCase()}"`));
  assert(selo.canonico.includes('"selada_em":"2026-12-30T23:04:00Z"'));
  const remontada = (await fecharEMontar("equilibrado")).lista;
  assertEquals((await calcularSelo(paraSelo(remontada.jogos))).hashHex, selo.hashHex);
  const adulterada = paraSelo(lista.jogos);
  adulterada.jogos[0] = { ...adulterada.jogos[0], custoCt: adulterada.jogos[0].custoCt + 1 };
  assertNotEquals((await calcularSelo(adulterada)).hashHex, selo.hashHex);

  // Conferência: sorteio = 6 dezenas do primeiro jogo de 8 (sena garantida); jogos pares não
  // registrados. Registrados + teria acertado = conferência de todos como registrados.
  const sorteadas = lista.jogos[0].dezenas.slice(0, 6);
  const selados = lista.jogos.map((j) => ({
    ordem: j.ordem,
    dezenas: j.dezenas,
    registrado: j.ordem % 2 === 1,
  }));
  const conf = conferirLista(selados, sorteadas);
  const todos = conferirLista(selados.map((j) => ({ ...j, registrado: true })), sorteadas);
  assertEquals(conf.totais.sena, 1);
  for (const f of ["sena", "quina", "quadra"] as const) {
    assertEquals(conf.totais[f] + conf.teriaAcertado[f], todos.totais[f]);
  }

  // Rateio: estimativa e líquido informado fecham no centavo; devolução da sobra também.
  const est = estimarRateio(123_456_789_01, 3000, cotas(COTAS));
  assertEquals(est.irCt! + est.liquidoCt, 123_456_789_01);
  assertEquals(est.parcelas.reduce((s, p) => s + p.valorCt, 0), est.liquidoCt);
  const rateio = ratearLiquido(est.liquidoCt, cotas(COTAS));
  assertEquals(rateio.parcelas.reduce((s, p) => s + p.valorCt, 0), est.liquidoCt);
  assertEquals(rateio.porTitular.reduce((s, p) => s + p.valorCt, 0), est.liquidoCt);
  assertEquals(rateio.porTitular.length, 7);
  const devolucao = distribuirMaiorResto(
    lista.sobraCt + 601,
    Array(COTAS).fill(1),
    cotas(COTAS).map((c) => c.numero),
  );
  assertEquals(devolucao.reduce((a, b) => a + b, 0), lista.sobraCt + 601);
});

Deno.test("integração: selo, compromisso e entrada usam o mesmo JCS e o mesmo SHA-256", async () => {
  const compromissoHex = await compromissoSemente(BOLAO, SEMENTE);
  assertEquals(
    compromissoHex,
    await sha256Hex(canonicalizar(["semente-v1", BOLAO.toLowerCase(), SEMENTE])),
  );
  const { lista } = await fecharEMontar("so6");
  assertEquals(lista.jogos.length, 150); // D-01: 90.000 = 150 jogos de 6
  const selo = await calcularSelo(paraSelo(lista.jogos));
  assertEquals(selo.canonico.length > 0 && selo.hashHex.length, 64);
});
