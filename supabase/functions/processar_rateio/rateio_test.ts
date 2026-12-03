import { assertEquals } from "jsr:@std/assert@1";
import vetores from "../../../vetores/maior_resto.json" with { type: "json" };
import {
  brutoDasFaixas,
  criarHandler,
  type EntradaRateio,
  montarEstimativa,
  montarFinal,
} from "./rateio.ts";

function entradaCom(opts: {
  faixas: EntradaRateio["faixas"];
  contagens: EntradaRateio["contagens"];
  cotas: number;
  aliquotaIrBp?: number;
}): EntradaRateio {
  return {
    bolao_id: "11111111-1111-4111-8111-111111111111",
    resultado_id: "22222222-2222-4222-8222-222222222222",
    fechamento_id: "33333333-3333-4333-8333-333333333333",
    aliquota_ir_bp: opts.aliquotaIrBp ?? 3000,
    faixas: opts.faixas,
    contagens: opts.contagens,
    cotas: Array.from({ length: opts.cotas }, (_, i) => ({
      cota_id: `00000000-0000-4000-8000-${String(i + 1).padStart(12, "0")}`,
      numero: i + 1,
      peso: 1,
      titular_id: `t-${i + 1}`,
    })),
  };
}

const faixas = {
  quina: { ganhadores: 10, valor_ct: 40_000, base: "bruto" as const },
  quadra: { ganhadores: 100, valor_ct: 1_000, base: "bruto" as const },
};

Deno.test("bruto = contagem × valor unitário das faixas", () => {
  assertEquals(brutoDasFaixas(faixas, { sena: 0, quina: 2, quadra: 40 }), {
    brutoCt: 120_000,
    base: "bruto",
    incompleta: false,
  });
});

Deno.test("faixa premiada sem valor deixa a estimativa incompleta", () => {
  assertEquals(
    brutoDasFaixas(
      { quina: { ganhadores: 1, valor_ct: null, base: "bruto" } },
      { sena: 0, quina: 1, quadra: 0 },
    ).incompleta,
    true,
  );
});

Deno.test("estimativa 120.000 com 30% → IR 36.000 e líquido 84.000", () => {
  const c = montarEstimativa(
    entradaCom({ faixas, contagens: { sena: 0, quina: 2, quadra: 40 }, cotas: 36 }),
  );
  assertEquals([c.bruto_ct, c.ir_ct, c.liquido_est_ct], [120_000, 36_000, 84_000]);
  assertEquals(c.estimativa_incompleta, false);
  assertEquals(c.parcelas.reduce((s, p) => s + p.valor_ct, 0), 84_000);
});

Deno.test("fonte líquida não aplica IR de novo", () => {
  const liq = { quina: { ganhadores: 1, valor_ct: 84_000, base: "liquido" as const } };
  const c = montarEstimativa(
    entradaCom({ faixas: liq, contagens: { sena: 0, quina: 1, quadra: 0 }, cotas: 36 }),
  );
  assertEquals(c.ir_ct, 0);
  assertEquals(c.liquido_est_ct, 84_000);
});

Deno.test("faixas de base mista aplicam a alíquota só sobre a parte bruta", () => {
  const mistas = {
    quina: { ganhadores: 10, valor_ct: 40_000, base: "bruto" as const },
    quadra: { ganhadores: 100, valor_ct: 1_000, base: "liquido" as const },
  };
  const c = montarEstimativa(
    entradaCom({ faixas: mistas, contagens: { sena: 0, quina: 2, quadra: 40 }, cotas: 36 }),
  );
  // 80.000 bruto da quina com 30% = 24.000 de IR; os 40.000 da quadra já vêm líquidos.
  assertEquals([c.bruto_ct, c.ir_ct, c.liquido_est_ct], [120_000, 24_000, 96_000]);
  assertEquals(c.parcelas.reduce((s, p) => s + p.valor_ct, 0), 96_000);
});

Deno.test("final 83.999 em 36 cotas soma exato", () => {
  const c = montarFinal(
    entradaCom({ faixas, contagens: { sena: 0, quina: 2, quadra: 40 }, cotas: 36 }),
    83_999,
    "arq1",
    "Tarifa",
    84_000,
  );
  assertEquals(c.parcelas.reduce((s, p) => s + p.valor_ct, 0), 83_999);
  const vetor = vetores.casos.find((caso) => caso.entrada.totalCt === 83_999)!;
  assertEquals(c.parcelas.map((p) => p.valor_ct), vetor.esperado);
  assertEquals(c.recebido_ct, 83_999);
  assertEquals(c.comprovante_id, "arq1");
  assertEquals(c.justificativa, "Tarifa");
});

Deno.test("handler HTTP exige token das tarefas na estimativa e JWT do organizador no liquido", async () => {
  const chamadas: Array<{ nome: string; params: Record<string, unknown> }> = [];
  const entrada = entradaCom({ faixas, contagens: { sena: 0, quina: 2, quadra: 40 }, cotas: 36 });
  const handler = criarHandler({
    tokenTarefas: "segredo-cron",
    resolverAtor: (jwt) => Promise.resolve(jwt === "jwt-org" ? "org-1" : null),
    rpc: (nome, params) => {
      chamadas.push({ nome, params });
      if (nome === "ler_entrada_rateio") return Promise.resolve(entrada);
      if (nome === "calcular_rateio") {
        return Promise.resolve({ id: "rateio-1", estado: "calculado" });
      }
      return Promise.reject(new Error("inesperado"));
    },
  });

  // Estimativa sem token -> 401
  const r401 = await handler(
    new Request("http://localhost/processar_rateio", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ bolao_id: entrada.bolao_id, modo: "estimativa" }),
    }),
  );
  assertEquals(r401.status, 401);

  // Estimativa com token -> 200
  const rEst = await handler(
    new Request("http://localhost/processar_rateio", {
      method: "POST",
      headers: {
        Authorization: "Bearer segredo-cron",
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ bolao_id: entrada.bolao_id, modo: "estimativa" }),
    }),
  );
  assertEquals(rEst.status, 200);

  // Liquido com JWT do organizador -> 200 e repassa p_ator_id
  const rLiq = await handler(
    new Request("http://localhost/processar_rateio", {
      method: "POST",
      headers: {
        Authorization: "Bearer jwt-org",
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        bolao_id: entrada.bolao_id,
        modo: "liquido",
        recebido_ct: 83_999,
        comprovante_id: "44444444-4444-4444-8444-444444444444",
        justificativa: "Tarifa",
      }),
    }),
  );
  assertEquals(rLiq.status, 200);
  const ult = chamadas.at(-1)!;
  assertEquals(ult.nome, "calcular_rateio");
  assertEquals(ult.params.p_metodo, "liquido_informado");
  assertEquals(ult.params.p_ator_id, "org-1");
});

Deno.test("handler HTTP converte erro P0001 da RPC em 409 {codigo}", async () => {
  const entrada = entradaCom({ faixas, contagens: { sena: 0, quina: 2, quadra: 40 }, cotas: 36 });
  const handler = criarHandler({
    tokenTarefas: "segredo-cron",
    resolverAtor: () => Promise.resolve("org-1"),
    rpc: (nome) => {
      if (nome === "ler_entrada_rateio") return Promise.resolve(entrada);
      const erro = Object.assign(new Error("justificativa_obrigatoria"), { code: "P0001" });
      return Promise.reject(erro);
    },
  });

  const resp = await handler(
    new Request("http://localhost/processar_rateio", {
      method: "POST",
      headers: {
        Authorization: "Bearer jwt-org",
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        bolao_id: entrada.bolao_id,
        modo: "liquido",
        recebido_ct: 83_999,
        comprovante_id: "44444444-4444-4444-8444-444444444444",
        justificativa: null,
      }),
    }),
  );
  assertEquals(resp.status, 409);
  assertEquals(await resp.json(), { codigo: "justificativa_obrigatoria" });
});
