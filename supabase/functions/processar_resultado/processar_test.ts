import { assertEquals } from "jsr:@std/assert@1";
import { conferirLista } from "../_shared/dominio/conferencia.ts";
import {
  criarHandler,
  type EntradaConferencia,
  paraConferenciaRpc,
  paraJogosSelados,
  processarBolao,
} from "./processar.ts";

const entrada: EntradaConferencia = {
  bolao_id: "b1",
  resultado_id: "r1",
  sorteadas: [4, 10, 17, 29, 44, 55],
  jogos: [
    {
      jogo_id: "j5",
      ordem: 5,
      dezenas: [4, 10, 17, 23, 44, 55],
      registrado: true,
      dezenas_reais: [4, 10, 17, 22, 44, 55],
      registro_versao: 1,
    },
    {
      jogo_id: "j4",
      ordem: 4,
      dezenas: [4, 10, 17, 22, 44, 55],
      registrado: false,
      dezenas_reais: null,
      registro_versao: null,
    },
    {
      jogo_id: "j2",
      ordem: 2,
      dezenas: [4, 10, 17, 29, 44, 1, 2, 3],
      registrado: true,
      dezenas_reais: [1, 2, 3, 4, 10, 17, 29, 44],
      registro_versao: 1,
    },
  ],
};

Deno.test("jogo corrigido usa o bilhete real e vale premio; omitido so 'teria acertado'", () => {
  const c = paraConferenciaRpc(
    entrada,
    conferirLista(paraJogosSelados(entrada), entrada.sorteadas),
  );
  assertEquals(c.find((x) => x.jogo_id === "j5"), {
    jogo_id: "j5",
    registro_versao: 1,
    acertos: 5,
    contagens: { sena: 0, quina: 1, quadra: 0 },
    vale_para_premio: true,
  });
  assertEquals(c.find((x) => x.jogo_id === "j4")!.vale_para_premio, false);
  assertEquals(c.find((x) => x.jogo_id === "j2")!.contagens, { sena: 0, quina: 3, quadra: 15 });
});

Deno.test("processarBolao chama aplicar_resultado uma vez com a conferencia", async () => {
  const chamadas: string[] = [];
  const rpc = (nome: string) => {
    chamadas.push(nome);
    return Promise.resolve(
      nome === "ler_entrada_conferencia" ? entrada : { estado_bolao: "sorteado" },
    );
  };
  assertEquals((await processarBolao(rpc, "b1", "r1")).ok, true);
  assertEquals(chamadas, ["ler_entrada_conferencia", "aplicar_resultado"]);
});

Deno.test("handler de lote exige token e isola erro de um bolao", async () => {
  const handler = criarHandler({
    tokenTarefas: "tok-ok",
    rpc: (nome, params) => {
      if (params.p_bolao_id === "b-erro") {
        return Promise.reject(new Error("estado_invalido"));
      }
      return Promise.resolve(
        nome === "ler_entrada_conferencia" ? entrada : { estado_bolao: "sorteado" },
      );
    },
  });

  const semToken = await handler(
    new Request("http://localhost/processar_resultado", {
      method: "POST",
      body: JSON.stringify({ itens: [] }),
    }),
  );
  assertEquals(semToken.status, 401);

  const resp = await handler(
    new Request("http://localhost/processar_resultado", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: "Bearer tok-ok",
      },
      body: JSON.stringify({
        itens: [
          { bolao_id: "b-erro", resultado_id: "r1" },
          { bolao_id: "b1", resultado_id: "r1" },
        ],
      }),
    }),
  );
  assertEquals(resp.status, 200);
  const corpo = await resp.json();
  assertEquals(corpo.resultados, [
    { bolaoId: "b-erro", ok: false, erro: "estado_invalido" },
    { bolaoId: "b1", ok: true },
  ]);
});
