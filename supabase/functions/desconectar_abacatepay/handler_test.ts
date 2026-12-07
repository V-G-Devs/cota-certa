import { assertEquals } from "jsr:@std/assert@1";
import { ErroAbacatePay } from "../_shared/infra/abacatepay.ts";
import { ClienteAbacatePayFalso } from "../_shared/infra/abacatepay_falso.ts";
import type { PortaConexao } from "../_shared/infra/conexao_abacatepay.ts";
import { desconectar } from "./handler.ts";

function porta(abertas: number, conexao = true, webhookRef: string | null = "webh_1") {
  const chamadas: string[] = [];
  const p: PortaConexao = {
    perfilDoAuth: () => Promise.resolve("perfil-1"),
    noBeta: () => Promise.resolve(true),
    guardarConexao: () => Promise.reject(new Error("não usado")),
    definirWebhook: () => Promise.resolve(),
    ativar: () => Promise.resolve(),
    desconectar: (id, motivo) => {
      chamadas.push(`desconectar ${id} ${motivo}`);
      return Promise.resolve(abertas);
    },
    conexaoAberta: () =>
      Promise.resolve(
        conexao ? { id: "con-1", status: "ativa", webhookRef, ambiente: "dev" } : null,
      ),
    lerSegredos: () => {
      chamadas.push("ler segredos");
      return Promise.resolve({ chave: "abc_dev_k", webhookSegredo: "s" });
    },
    apagarSegredos: (id, ref) => {
      chamadas.push(`apagar ${id} ${ref}`);
      return Promise.resolve();
    },
  };
  return { p, chamadas };
}

Deno.test("sem cobranças abertas: desconecta e remove o webhook no provedor", async () => {
  const ap = new ClienteAbacatePayFalso();
  const { p, chamadas } = porta(0);
  const remover = ap.removerWebhook.bind(ap);
  ap.removerWebhook = (id) => {
    chamadas.push(`remover ${id}`);
    return remover(id);
  };
  const r = await desconectar("perfil-1", { porta: p, clienteAbacatePay: () => ap });
  assertEquals([r.status, r.corpo], [200, { status: "desconectada", cobrancas_abertas: 0 }]);
  assertEquals(ap.removidos, ["webh_1"]);
  assertEquals(chamadas, [
    "desconectar con-1 organizador",
    "ler segredos",
    "remover webh_1",
    "apagar con-1 webh_1",
  ]);
});

Deno.test("com cobranças abertas: mantém o webhook até vencerem", async () => {
  const ap = new ClienteAbacatePayFalso();
  const { p, chamadas } = porta(2);
  const r = await desconectar("perfil-1", { porta: p, clienteAbacatePay: () => ap });
  assertEquals(r.corpo, { status: "desconectada", cobrancas_abertas: 2 });
  assertEquals(ap.removidos, []);
  assertEquals(chamadas, ["desconectar con-1 organizador"]);
});

Deno.test("falha ao remover o webhook não desfaz a desconexão", async () => {
  const ap = new ClienteAbacatePayFalso();
  ap.indisponivel = true;
  const { p, chamadas } = porta(0);
  const logs: string[] = [];
  const warn = console.warn;
  console.warn = (linha: string) => logs.push(linha);
  try {
    const r = await desconectar("perfil-1", { porta: p, clienteAbacatePay: () => ap });
    assertEquals([r.status, r.corpo], [200, { status: "desconectada", cobrancas_abertas: 0 }]);
  } finally {
    console.warn = warn;
  }
  assertEquals(chamadas, ["desconectar con-1 organizador", "ler segredos"]);
  assertEquals(logs.map((linha) => JSON.parse(linha)), [
    { fn: "desconectar_abacatepay", etapa: "limpeza", codigo: "indisponivel" },
  ]);
});

Deno.test("webhook já ausente no provedor permite apagar os segredos", async () => {
  const ap = new ClienteAbacatePayFalso();
  ap.removerWebhook = () => Promise.reject(new ErroAbacatePay("nao_encontrada", 404));
  const { p, chamadas } = porta(0);
  await desconectar("perfil-1", { porta: p, clienteAbacatePay: () => ap });
  assertEquals(chamadas.at(-1), "apagar con-1 webh_1");
});

Deno.test("sem webhook cadastrado, apaga os segredos sem consultar o provedor", async () => {
  const { p, chamadas } = porta(0, true, null);
  await desconectar("perfil-1", {
    porta: p,
    clienteAbacatePay: () => {
      throw new Error("não usado");
    },
  });
  assertEquals(chamadas, ["desconectar con-1 organizador", "apagar con-1 null"]);
});

Deno.test("sem conexão aberta responde 404 sem_conexao", async () => {
  const { p } = porta(0, false);
  const r = await desconectar("perfil-1", {
    porta: p,
    clienteAbacatePay: () => new ClienteAbacatePayFalso(),
  });
  assertEquals([r.status, r.corpo], [404, { codigo: "conexao_ausente" }]);
});
