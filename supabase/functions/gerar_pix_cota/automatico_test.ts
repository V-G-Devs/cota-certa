import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { ClienteAbacatePayFalso } from "../_shared/infra/abacatepay_falso.ts";
import {
  type ContextoCobranca,
  ErroCobranca,
  gerarCobrancaAutomatica,
  type PortaCobranca,
} from "./automatico.ts";

const AGORA = new Date("2026-12-29T12:00:00Z");

function cenario(over: Partial<ContextoCobranca> = {}) {
  const ctx: ContextoCobranca = {
    modo: "automatico",
    noBeta: true,
    conexaoId: "con-1",
    conexaoStatus: "ativa",
    cobrancaRef: null,
    valorCt: 5000,
    expiraEm: "2026-12-29T12:48:00Z",
    nomeRecebedor: "Carlos A. Silva",
    estado: "aguardando",
    ...over,
  };
  const registradas: unknown[][] = [];
  let reservada = false;
  const porta: PortaCobranca = {
    contexto: () => Promise.resolve({ ...ctx }),
    lerSegredos: () => Promise.resolve({ chave: "abc_dev_k", webhookSegredo: "s" }),
    reservarCriacao: () => {
      if (ctx.conexaoStatus !== "ativa") return Promise.resolve("conexao_inativa");
      if (reservada || ctx.cobrancaRef) return Promise.resolve("ocupada");
      reservada = true;
      return Promise.resolve("reservada");
    },
    registrarCobranca: (...a) => {
      registradas.push(a);
      ctx.cobrancaRef = a[1];
      return Promise.resolve();
    },
  };
  const ap = new ClienteAbacatePayFalso();
  return {
    ctx,
    porta,
    ap,
    registradas,
    deps: { porta, clienteAbacatePay: () => ap, agora: () => AGORA },
  };
}

Deno.test("cria cobrança com valor e validade da reserva e registra no pagamento", async () => {
  const { ap, deps, registradas } = cenario();
  const r = (await gerarCobrancaAutomatica("pag-1", deps))!;
  assertEquals(ap.cobrancas.length, 1);
  assertEquals(ap.cobrancas[0].valorCt, 5000);
  assertEquals(ap.cobrancas[0].referencia, "pag-1");
  assertEquals(Math.round((Date.parse(ap.cobrancas[0].expiraEm) - Date.now()) / 1000) > 2800, true);
  assertEquals(registradas[0].slice(0, 3), ["pag-1", ap.cobrancas[0].id, "con-1"]);
  assertEquals(r.recebedor, "Carlos A. Silva");
  assertEquals(r.aviso, "Confira no seu banco se o nome do recebedor é este antes de confirmar");
  assertEquals(r.brCode, ap.cobrancas[0].brCode);
});

Deno.test("timeout na criação: recupera pela referência antes de devolver o Pix", async () => {
  const { ap, deps } = cenario();
  ap.timeoutDepoisDeCriar = 1;
  const r = (await gerarCobrancaAutomatica("pag-1", deps))!;
  await gerarCobrancaAutomatica("pag-1", deps);
  assertEquals(ap.chamadasCriar, 1);
  assertEquals(r.brCode, ap.cobrancas[0].brCode);
});

Deno.test("S4-B: conexão desligada após leitura dos segredos impede o POST", async () => {
  const { ap, ctx, deps, registradas } = cenario();
  ap.listarCobrancas = () => {
    ctx.conexaoStatus = "desconectada";
    return Promise.resolve([]);
  };
  const e = await assertRejects(() => gerarCobrancaAutomatica("pag-1", deps), ErroCobranca);
  assertEquals(e.codigo, "conexao_inativa");
  assertEquals(ap.chamadasCriar, 0);
  assertEquals(registradas.length, 0);
});

Deno.test("E4: duas chamadas simultâneas devolvem a mesma cobrança e só uma cria", async () => {
  const { ap, deps } = cenario();
  const resultados = await Promise.all([
    gerarCobrancaAutomatica("pag-1", deps),
    gerarCobrancaAutomatica("pag-1", deps),
  ]);
  assertEquals(ap.chamadasCriar, 1);
  assertEquals(resultados[0], resultados[1]);
});

Deno.test("E4: a referência que veio da listagem também precisa corresponder ao pagamento", async () => {
  const { ap, deps, registradas } = cenario();
  const outra = await ap.criarCobrancaPix({
    valorCt: 5000,
    descricao: "x",
    expiraEmSegundos: 600,
    referencia: "pag-2",
  });
  ap.listarCobrancas = () => Promise.resolve([outra]);
  const e = await assertRejects(() => gerarCobrancaAutomatica("pag-1", deps), ErroCobranca);
  assertEquals(e.codigo, "cobranca_divergente");
  assertEquals(registradas.length, 0);
});

Deno.test("pagamento com cobrança registrada reusa a mesma (consulta, não cria)", async () => {
  const { ap, deps } = cenario();
  await gerarCobrancaAutomatica("pag-1", deps);
  await gerarCobrancaAutomatica("pag-1", deps);
  assertEquals(ap.chamadasCriar, 1);
});

Deno.test("conexão desconectada responde conexao_inativa", async () => {
  const { deps } = cenario({ conexaoStatus: "desconectada" });
  const e = await assertRejects(() => gerarCobrancaAutomatica("pag-1", deps), ErroCobranca);
  assertEquals(e.codigo, "conexao_inativa");
});

Deno.test("fora do beta responde recurso_desligado", async () => {
  const { deps } = cenario({ noBeta: false });
  const e = await assertRejects(() => gerarCobrancaAutomatica("pag-1", deps), ErroCobranca);
  assertEquals(e.codigo, "recurso_desligado");
});

Deno.test("reserva com menos de 5 min responde reserva_quase_vencida sem chamar a API", async () => {
  const { ap, deps } = cenario({ expiraEm: "2026-12-29T12:04:00Z" });
  const e = await assertRejects(() => gerarCobrancaAutomatica("pag-1", deps), ErroCobranca);
  assertEquals(e.codigo, "reserva_quase_vencida");
  assertEquals(ap.chamadasCriar, 0);
});

Deno.test("cobrança achada com valor diferente não é usada", async () => {
  const { ap, deps } = cenario();
  await ap.criarCobrancaPix({
    valorCt: 4000,
    descricao: "x",
    expiraEmSegundos: 600,
    referencia: "pag-1",
  });
  const e = await assertRejects(() => gerarCobrancaAutomatica("pag-1", deps), ErroCobranca);
  assertEquals(e.codigo, "cobranca_divergente");
});

Deno.test("modo simples não é tratado aqui", async () => {
  const { deps } = cenario({ modo: "simples" });
  assertEquals(await gerarCobrancaAutomatica("pag-1", deps).catch(() => "erro"), null);
});
