import { assertEquals } from "jsr:@std/assert@1";
import { ErroAbacatePay } from "../_shared/infra/abacatepay.ts";
import { ClienteAbacatePayFalso } from "../_shared/infra/abacatepay_falso.ts";
import { criarHandler, type PortaReconciliar, reconciliar } from "./reconciliar.ts";

const AGORA = new Date("2026-12-29T12:00:00.000Z");

function cenario() {
  const ap = new ClienteAbacatePayFalso();
  const aplicados: unknown[][] = [];
  const registrados: unknown[][] = [];
  const apagadas: string[] = [];
  const estado = {
    cobrancas: [] as {
      pagamentoId: string;
      cobrancaRef: string;
      conexaoId: string;
      entradaRecebidaEm: string | null;
    }[],
    semCobranca: [] as { pagamentoId: string; conexaoId: string }[],
    limpar: [] as { id: string; webhookRef: string | null }[],
  };
  const porta: PortaReconciliar = {
    conexaoWebhook: () =>
      Promise.resolve({ ambiente: "dev", chave: "abc_dev_k", webhookSegredo: "s" }),
    registrarEntrada: () => Promise.reject(new Error("não usado")),
    lerEntrada: () => Promise.resolve(null),
    marcarEntrada: () => Promise.resolve(),
    ativarConexao: () => Promise.resolve(),
    aplicarPagamento: (...a) => {
      aplicados.push(a);
      return Promise.resolve("confirmado");
    },
    entradasParaReprocessar: () => Promise.resolve([]),
    cobrancasParaReconciliar: () => Promise.resolve(estado.cobrancas),
    pagamentosSemCobranca: () => Promise.resolve(estado.semCobranca),
    registrarCobranca: (...a) => {
      registrados.push(a);
      return Promise.resolve();
    },
    conexoesParaLimpar: () => Promise.resolve(estado.limpar),
    apagarSegredos: (id) => {
      apagadas.push(id);
      return Promise.resolve();
    },
  };
  const deps = { porta, clienteAbacatePay: () => ap, agora: () => AGORA };
  return { ap, aplicados, registrados, apagadas, estado, deps };
}

async function nova(ap: ClienteAbacatePayFalso, referencia: string, valorCt = 5000) {
  return await ap.criarCobrancaPix({ valorCt, descricao: "x", expiraEmSegundos: 600, referencia });
}

Deno.test("cobrança PAID sem webhook confirma pela reconciliação com a hora da consulta", async () => {
  const c = cenario();
  const cob = await nova(c.ap, "pag-1");
  c.ap.pagar(cob.id);
  c.estado.cobrancas.push({
    pagamentoId: "pag-1",
    cobrancaRef: cob.id,
    conexaoId: "con-1",
    entradaRecebidaEm: null,
  });
  const r = await reconciliar(c.deps);
  assertEquals(r, { entradas: 0, cobrancas: 1, confirmadas: 1, erros: 0 });
  assertEquals(c.aplicados[0], [cob.id, 5000, 80, AGORA.toISOString(), null]);
});

Deno.test("com webhook anterior, usa o instante dele (L-75)", async () => {
  const c = cenario();
  const cob = await nova(c.ap, "pag-1");
  c.ap.pagar(cob.id);
  c.estado.cobrancas.push({
    pagamentoId: "pag-1",
    cobrancaRef: cob.id,
    conexaoId: "con-1",
    entradaRecebidaEm: "2026-12-29T11:50:00.000Z",
  });
  await reconciliar(c.deps);
  assertEquals(c.aplicados[0][3], "2026-12-29T11:50:00.000Z");
});

Deno.test("cobrança ainda pendente não chama o banco", async () => {
  const c = cenario();
  const cob = await nova(c.ap, "pag-1");
  c.estado.cobrancas.push({
    pagamentoId: "pag-1",
    cobrancaRef: cob.id,
    conexaoId: "con-1",
    entradaRecebidaEm: null,
  });
  assertEquals((await reconciliar(c.deps)).confirmadas, 0);
  assertEquals(c.aplicados.length, 0);
});

Deno.test("provedor indisponível adia sem marcar nada como pago", async () => {
  const c = cenario();
  const cob = await nova(c.ap, "pag-1");
  c.ap.pagar(cob.id);
  c.estado.cobrancas.push({
    pagamentoId: "pag-1",
    cobrancaRef: cob.id,
    conexaoId: "con-1",
    entradaRecebidaEm: null,
  });
  c.ap.indisponivel = true;
  const r = await reconciliar(c.deps);
  assertEquals(r.adiado, true);
  assertEquals(c.aplicados.length, 0);
});

Deno.test("pagamento sem cobranca_ref acha a cobrança pela referência e registra", async () => {
  const c = cenario();
  const cob = await nova(c.ap, "pag-7");
  c.estado.semCobranca.push({ pagamentoId: "pag-7", conexaoId: "con-1" });
  await reconciliar(c.deps);
  assertEquals(c.registrados[0].slice(0, 3), ["pag-7", cob.id, "con-1"]);
  assertEquals(c.ap.chamadasCriar, 1, "não cria cobrança nova");
});

Deno.test("conexão desconectada sem cobrança aberta: remove o webhook e apaga os segredos", async () => {
  const c = cenario();
  c.estado.limpar.push({ id: "con-9", webhookRef: "webh_9" });
  await reconciliar(c.deps);
  assertEquals(c.ap.removidos, ["webh_9"]);
  assertEquals(c.apagadas, ["con-9"]);
});

Deno.test("cron retenta a limpeza quando a remoção do webhook falha", async () => {
  const c = cenario();
  c.estado.limpar.push({ id: "con-9", webhookRef: "webh_9" });
  const remover = c.ap.removerWebhook.bind(c.ap);
  c.ap.removerWebhook = () => Promise.reject(new ErroAbacatePay("sem_permissao", 403));
  assertEquals((await reconciliar(c.deps)).erros, 1);
  assertEquals(c.apagadas, []);
  c.ap.removerWebhook = remover;
  assertEquals((await reconciliar(c.deps)).erros, 0);
  assertEquals(c.ap.removidos, ["webh_9"]);
  assertEquals(c.apagadas, ["con-9"]);
});

Deno.test("cron mantém pendente quando há webhook mas os segredos estão inacessíveis", async () => {
  const c = cenario();
  c.estado.limpar.push({ id: "con-9", webhookRef: "webh_9" });
  c.deps.porta.conexaoWebhook = () => Promise.resolve(null);
  assertEquals((await reconciliar(c.deps)).erros, 1);
  assertEquals(c.apagadas, []);
});

Deno.test("cron conclui quando a remoção anterior já excluiu o webhook", async () => {
  const c = cenario();
  c.estado.limpar.push({ id: "con-9", webhookRef: "webh_9" });
  c.ap.removerWebhook = () => Promise.reject(new ErroAbacatePay("nao_encontrada", 404));
  assertEquals((await reconciliar(c.deps)).erros, 0);
  assertEquals(c.apagadas, ["con-9"]);
});

Deno.test("handler: sem o token de serviço responde 401", async () => {
  const c = cenario();
  const h = criarHandler({ ...c.deps, tokenServico: "tok" });
  assertEquals(
    (await h(
      new Request("http://x", { method: "POST", headers: { authorization: "Bearer outro" } }),
    )).status,
    401,
  );
  assertEquals(
    (await h(new Request("http://x", { method: "POST", headers: { authorization: "Bearer tok" } })))
      .status,
    200,
  );
});
