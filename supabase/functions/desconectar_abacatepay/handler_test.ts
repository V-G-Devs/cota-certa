import { assertEquals } from "jsr:@std/assert@1";
import { ClienteAbacatePayFalso } from "../_shared/infra/abacatepay_falso.ts";
import type { PortaConexao } from "../_shared/infra/conexao_abacatepay.ts";
import { desconectar } from "./handler.ts";

function porta(abertas: number, conexao = true) {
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
        conexao ? { id: "con-1", status: "ativa", webhookRef: "webh_1", ambiente: "dev" } : null,
      ),
    lerSegredos: () => Promise.resolve({ chave: "abc_dev_k", webhookSegredo: "s" }),
  };
  return { p, chamadas };
}

Deno.test("sem cobranças abertas: desconecta e remove o webhook no provedor", async () => {
  const ap = new ClienteAbacatePayFalso();
  const { p, chamadas } = porta(0);
  const r = await desconectar("perfil-1", { porta: p, clienteAbacatePay: () => ap });
  assertEquals([r.status, r.corpo], [200, { status: "desconectada", cobrancas_abertas: 0 }]);
  assertEquals(ap.removidos, ["webh_1"]);
  assertEquals(chamadas, ["desconectar con-1 organizador"]);
});

Deno.test("com cobranças abertas: mantém o webhook até vencerem", async () => {
  const ap = new ClienteAbacatePayFalso();
  const { p } = porta(2);
  const r = await desconectar("perfil-1", { porta: p, clienteAbacatePay: () => ap });
  assertEquals(r.corpo, { status: "desconectada", cobrancas_abertas: 2 });
  assertEquals(ap.removidos, []);
});

Deno.test("falha ao remover o webhook não desfaz a desconexão", async () => {
  const ap = new ClienteAbacatePayFalso();
  ap.indisponivel = true;
  const { p } = porta(0);
  const r = await desconectar("perfil-1", { porta: p, clienteAbacatePay: () => ap });
  assertEquals(r.corpo, { status: "desconectada", cobrancas_abertas: 0 });
});

Deno.test("sem conexão aberta responde 404 sem_conexao", async () => {
  const { p } = porta(0, false);
  const r = await desconectar("perfil-1", {
    porta: p,
    clienteAbacatePay: () => new ClienteAbacatePayFalso(),
  });
  assertEquals([r.status, r.corpo], [404, { codigo: "conexao_ausente" }]);
});
