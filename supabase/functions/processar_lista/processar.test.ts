import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import type { ListaMontada } from "../_shared/dominio/montagem.ts";
import { compromissoSemente } from "../_shared/dominio/semente.ts";
import {
  criarHandler,
  type DepsProcessar,
  type EntradaBanco,
  ErroServico,
  listaParaBanco,
  processar,
} from "./processar.ts";

const ID = "00000000-0000-0000-0000-000000000001";
const SEMENTE = "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f";
const COMPROMISSO = await compromissoSemente(ID, SEMENTE);
const BASE_HASH = "a".repeat(64);

function entradaBase(sobrescrita: Partial<EntradaBanco> = {}): EntradaBanco {
  return {
    bolao_id: ID,
    base: "final",
    base_hash: BASE_HASH,
    semente_hex: SEMENTE,
    compromisso_hex: COMPROMISSO,
    formato: "so6",
    modo_numeros: "surpresinha",
    orcamento_ct: 90000,
    preco_base_ct: 600,
    universo: 60,
    dezenas_max: 15,
    ranking: [],
    jogos_manuais: [],
    algoritmo_versao: "montagem-v1",
    ...sobrescrita,
  };
}

function depsFalsos(
  entrada: EntradaBanco | (() => EntradaBanco),
  gravado: ListaMontada[],
  aoGravar?: (lista: ListaMontada) => string,
): DepsProcessar {
  return {
    lerEntrada: () => Promise.resolve(typeof entrada === "function" ? entrada() : entrada),
    gravar: (_id, _base, _hash, lista) => {
      gravado.push(lista);
      return Promise.resolve(aoGravar ? aoGravar(lista) : "lista-1");
    },
  };
}

Deno.test("36 cotas de 2.500 com base 600 geram 150 jogos, custo 90.000, sobra 0", async () => {
  const gravado: ListaMontada[] = [];
  const r = await processar({ bolao_id: ID, base: "final" }, depsFalsos(entradaBase(), gravado));
  assertEquals(r.lista_id, "lista-1");
  assertEquals(r.jogos, 150);
  assertEquals(gravado[0].custoCt, 90000);
  assertEquals(gravado[0].sobraCt, 0);
});

Deno.test("orcamento 500 gera lista vazia com sobra 500 (D-13.3)", async () => {
  const gravado: ListaMontada[] = [];
  const r = await processar(
    { bolao_id: ID, base: "final" },
    depsFalsos(entradaBase({ orcamento_ct: 500 }), gravado),
  );
  assertEquals(r.jogos, 0);
  assertEquals(gravado[0].custoCt, 0);
  assertEquals(gravado[0].sobraCt, 500);
});

Deno.test("equilibrado com 90.000 gera 2 jogos de 8 e 94 de 6, sobra 0 (item 18)", async () => {
  const gravado: ListaMontada[] = [];
  const r = await processar(
    { bolao_id: ID, base: "final" },
    depsFalsos(entradaBase({ formato: "equilibrado", orcamento_ct: 90000 }), gravado),
  );
  assertEquals(r.jogos, 96);
  const de8 = gravado[0].jogos.filter((j) => j.dezenas.length === 8).length;
  const de6 = gravado[0].jogos.filter((j) => j.dezenas.length === 6).length;
  assertEquals(de8, 2);
  assertEquals(de6, 94);
  assertEquals(gravado[0].custoCt, 90000);
  assertEquals(gravado[0].sobraCt, 0);
});

Deno.test("manual com dois jogos de 7 e orcamento 9.000 completa a sobra com surpresinha (item 19)", async () => {
  const gravado: ListaMontada[] = [];
  const r = await processar(
    { bolao_id: ID, base: "final" },
    depsFalsos(
      entradaBase({
        modo_numeros: "manual",
        orcamento_ct: 9000,
        jogos_manuais: [
          [1, 2, 3, 4, 5, 6, 7],
          [1, 2, 3, 4, 5, 8, 9],
        ],
      }),
      gravado,
    ),
  );
  assertEquals(r.jogos, 3);
  assertEquals(gravado[0].jogos[2].dezenas, [9, 20, 22, 31, 44, 57]);
  assertEquals(gravado[0].jogos[2].origem, "surpresinha");
  assertEquals(gravado[0].sobraCt, 0);
  assertEquals((listaParaBanco(gravado[0]).resumo as Record<string, unknown>).surpresinha, [
    { contexto: "jogo-3-0", quantidade: 1, ordens: [3] },
  ]);
});

Deno.test("semente que nao confere com o compromisso nao grava", async () => {
  const gravado: ListaMontada[] = [];
  const entrada = entradaBase({ semente_hex: "f".repeat(64) });
  await assertRejects(
    () => processar({ bolao_id: ID, base: "final" }, depsFalsos(entrada, gravado)),
    ErroServico,
    "semente_nao_confere",
  );
  assertEquals(gravado.length, 0);
});

Deno.test("mesma entrada gera a mesma lista (reproducao)", async () => {
  const g1: ListaMontada[] = [];
  const g2: ListaMontada[] = [];
  const entrada = entradaBase({
    modo_numeros: "sugestoes",
    orcamento_ct: 3000,
    ranking: [
      { dezena: 10, votos: 4 },
      { dezena: 17, votos: 3 },
      { dezena: 23, votos: 3 },
      { dezena: 6, votos: 2 },
      { dezena: 41, votos: 1 },
      { dezena: 58, votos: 1 },
    ],
  });
  await processar({ bolao_id: ID, base: "provisoria" }, depsFalsos(entrada, g1));
  await processar({ bolao_id: ID, base: "final" }, depsFalsos(entrada, g2));
  assertEquals(g1[0], g2[0]);
});

Deno.test("base_mudou reler entrada e tenta uma vez antes de falhar", async () => {
  let tentativas = 0;
  const gravado: ListaMontada[] = [];
  const r = await processar(
    { bolao_id: ID, base: "provisoria" },
    depsFalsos(entradaBase({ orcamento_ct: 1200 }), gravado, () => {
      tentativas++;
      if (tentativas === 1) throw new ErroServico("base_mudou");
      return "lista-2";
    }),
  );
  assertEquals(tentativas, 2);
  assertEquals(r.lista_id, "lista-2");
});

Deno.test("handler recusa sem token de servico com 401 e devolve 409 em conflito", async () => {
  const handler = criarHandler({
    tokenServico: "segredo-super-fixo",
    processarPedido: () => Promise.reject(new ErroServico("semente_nao_confere")),
  });

  const semToken = await handler(
    new Request("http://localhost/processar_lista", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ bolao_id: ID, base: "final" }),
    }),
  );
  assertEquals(semToken.status, 401);

  const conflito = await handler(
    new Request("http://localhost/processar_lista", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: "Bearer segredo-super-fixo",
      },
      body: JSON.stringify({ bolao_id: ID, base: "final" }),
    }),
  );
  assertEquals(conflito.status, 409);
  assertEquals(await conflito.json(), { codigo: "semente_nao_confere" });
});
