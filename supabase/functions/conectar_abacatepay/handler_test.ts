import { assert, assertEquals } from "jsr:@std/assert@1";
import { ErroAbacatePay } from "../_shared/infra/abacatepay.ts";
import { ClienteAbacatePayFalso } from "../_shared/infra/abacatepay_falso.ts";
import type { ConexaoAberta, PortaConexao } from "../_shared/infra/conexao_abacatepay.ts";
import { conectar, criarHandler, type DepsConectar, VALOR_PIX_TESTE_CT } from "./handler.ts";

const CHAVE = "abc_dev_chave_do_organizador_123";

function bancoFalso(over: Partial<PortaConexao> = {}) {
  const estado = {
    conexoes: [] as (Omit<ConexaoAberta, "status"> & {
      status: string;
      chave: string;
      segredo: string;
      motivo?: string;
    })[],
    noBeta: true,
  };
  const porta: PortaConexao = {
    perfilDoAuth: (a) => Promise.resolve(a === "auth-1" ? "perfil-1" : null),
    noBeta: () => Promise.resolve(estado.noBeta),
    guardarConexao: (e) => {
      if (!estado.noBeta) return Promise.reject(new Error("recurso_desligado"));
      const id = `con-${estado.conexoes.length + 1}`;
      estado.conexoes.push({
        id,
        status: "testando",
        webhookRef: null,
        ambiente: e.ambiente,
        chave: e.chave,
        segredo: e.webhookSegredo,
      });
      return Promise.resolve(id);
    },
    definirWebhook: (id, ref) => {
      estado.conexoes.find((c) => c.id === id)!.webhookRef = ref;
      return Promise.resolve();
    },
    ativar: (id) => {
      estado.conexoes.find((c) => c.id === id)!.status = "ativa";
      return Promise.resolve();
    },
    desconectar: (id, motivo, webhookRef?: string) => {
      const c = estado.conexoes.find((x) => x.id === id)!;
      c.status = "desconectada";
      c.motivo = motivo;
      c.webhookRef = webhookRef ?? c.webhookRef;
      return Promise.resolve(0);
    },
    apagarSegredos: (id) => {
      const c = estado.conexoes.find((x) => x.id === id)!;
      c.chave = "";
      c.segredo = "";
      return Promise.resolve();
    },
    conexaoAberta: () =>
      Promise.resolve(
        (estado.conexoes.filter((c) => c.status === "testando" || c.status === "ativa")
          .at(-1) as ConexaoAberta | undefined) ?? null,
      ),
    lerSegredos: (id) => {
      const c = estado.conexoes.find((x) => x.id === id);
      return Promise.resolve(c ? { chave: c.chave, webhookSegredo: c.segredo } : null);
    },
    ...over,
  };
  return { estado, porta };
}

function deps(ap: ClienteAbacatePayFalso, porta: PortaConexao): DepsConectar {
  return {
    porta,
    clienteAbacatePay: () => ap,
    urlWebhook: "https://exemplo.supabase.co/functions/v1/webhook_cota",
    gerarSegredo: () => "s".repeat(43),
    permiteDev: true,
  };
}

const entrada = { chave: CHAVE, declaro_sem_saque: true, taxa_politica: "organizador" };

Deno.test("fora do beta responde 403 recurso_desligado", async () => {
  const { estado, porta } = bancoFalso();
  estado.noBeta = false;
  const ap = new ClienteAbacatePayFalso();
  const r = await conectar("perfil-1", entrada, deps(ap, porta));
  assertEquals([r.status, r.corpo], [403, { codigo: "recurso_desligado" }]);
  assertEquals(ap.webhooks.length, 0);
});

Deno.test("sem declaração de saque responde 400", async () => {
  const { porta } = bancoFalso();
  const r = await conectar(
    "perfil-1",
    { ...entrada, declaro_sem_saque: false },
    deps(new ClienteAbacatePayFalso(), porta),
  );
  assertEquals([r.status, r.corpo], [400, { codigo: "declaracao_saque_obrigatoria" }]);
});

Deno.test("sem ABACATEPAY_PERMITE_DEV (produção), chave abc_dev_ é recusada antes de guardar", async () => {
  const { porta, estado } = bancoFalso();
  const ap = new ClienteAbacatePayFalso();
  const r = await conectar("perfil-1", entrada, { ...deps(ap, porta), permiteDev: false });
  assertEquals([r.status, r.corpo], [400, { codigo: "chave_de_teste_recusada" }]);
  assertEquals(estado.conexoes.length, 0, "nada guardado no Vault");
});

Deno.test("sem ABACATEPAY_PERMITE_DEV, chave abc_prod_ segue normalmente", async () => {
  const { porta, estado } = bancoFalso();
  const r = await conectar("perfil-1", { ...entrada, chave: "abc_prod_chave_do_organizador_123" }, {
    ...deps(new ClienteAbacatePayFalso(), porta),
    permiteDev: false,
  });
  assertEquals(r.status, 200);
  assertEquals(estado.conexoes[0].ambiente, "producao");
});

Deno.test("chave fora do formato abc_dev_/abc_prod_ responde chave_invalida", async () => {
  const { porta } = bancoFalso();
  const r = await conectar(
    "perfil-1",
    { ...entrada, chave: "qualquer" },
    deps(new ClienteAbacatePayFalso(), porta),
  );
  assertEquals([r.status, r.corpo], [400, { codigo: "chave_invalida" }]);
});

Deno.test("conecta: guarda, cria webhook com segredo na URL e Pix de teste de R$ 1,00", async () => {
  const { estado, porta } = bancoFalso();
  const ap = new ClienteAbacatePayFalso();
  const r = await conectar("perfil-1", entrada, deps(ap, porta));
  assertEquals(r.status, 200);
  assertEquals(VALOR_PIX_TESTE_CT, 100, "mínimo da API v2 (D-14.1 previa R$ 0,01)");
  assertEquals(ap.cobrancas[0].valorCt, 100);
  assertEquals(ap.cobrancas[0].referencia, "teste:con-1");
  assertEquals(
    ap.webhooks[0].endpoint,
    `https://exemplo.supabase.co/functions/v1/webhook_cota?conexao=con-1&webhookSecret=${
      "s".repeat(43)
    }`,
  );
  assertEquals(ap.webhooks[0].eventos, ["transparent.completed"]);
  assertEquals(estado.conexoes[0].ambiente, "dev");
  assertEquals(estado.conexoes[0].webhookRef, ap.webhooks[0].id);
  const corpo = r.corpo as Record<string, unknown>;
  assertEquals(corpo.status, "testando");
  assert(!JSON.stringify(corpo).includes(CHAVE), "chave não volta ao cliente");
  assert(!JSON.stringify(corpo).includes("s".repeat(43)), "segredo do webhook não volta");
});

Deno.test("chave sem WEBHOOK:CREATE responde permissao_webhook_faltando e desfaz a conexão", async () => {
  const { estado, porta } = bancoFalso();
  const ap = new ClienteAbacatePayFalso();
  ap.semPermissao.add("webhook");
  const r = await conectar("perfil-1", entrada, deps(ap, porta));
  assertEquals([r.status, r.corpo], [400, { codigo: "permissao_webhook_faltando" }]);
  assertEquals(estado.conexoes[0].status, "desconectada");
  assertEquals(estado.conexoes[0].chave, "");
});

Deno.test("chave sem TRANSPARENT:CREATE responde permissao_cobranca_faltando e remove o webhook", async () => {
  const { estado, porta } = bancoFalso();
  const ap = new ClienteAbacatePayFalso();
  ap.semPermissao.add("cobranca");
  const remover = ap.removerWebhook.bind(ap);
  ap.removerWebhook = (id) => {
    assertEquals(estado.conexoes[0].status, "desconectada");
    assertEquals(estado.conexoes[0].chave, CHAVE);
    return remover(id);
  };
  const r = await conectar("perfil-1", entrada, deps(ap, porta));
  assertEquals([r.status, r.corpo], [400, { codigo: "permissao_cobranca_faltando" }]);
  assertEquals(ap.webhooks.length, 0);
  assertEquals(estado.conexoes[0].status, "desconectada");
  assertEquals(estado.conexoes[0].chave, "");
});

Deno.test("rollback guarda referência e segredos para o cron quando a remoção falha", async () => {
  const { estado, porta } = bancoFalso({
    definirWebhook: () => Promise.reject(new Error("falha ao persistir referência")),
  });
  const ap = new ClienteAbacatePayFalso();
  ap.removerWebhook = () => Promise.reject(new ErroAbacatePay("indisponivel", 503));
  const r = await conectar("perfil-1", entrada, deps(ap, porta));
  assertEquals([r.status, r.corpo], [500, { codigo: "erro_inesperado" }]);
  assertEquals(estado.conexoes[0].status, "desconectada");
  assertEquals(estado.conexoes[0].webhookRef, ap.webhooks[0].id);
  assertEquals(estado.conexoes[0].chave, CHAVE);
});

Deno.test("AbacatePay fora do ar responde 503 e não deixa conexão pela metade", async () => {
  const { estado, porta } = bancoFalso();
  const ap = new ClienteAbacatePayFalso();
  ap.indisponivel = true;
  const r = await conectar("perfil-1", entrada, deps(ap, porta));
  assertEquals([r.status, r.corpo], [503, { codigo: "abacatepay_indisponivel" }]);
  assertEquals(estado.conexoes[0].status, "desconectada");
});

Deno.test("verificar: Pix de teste pago ativa a conexão", async () => {
  const { estado, porta } = bancoFalso();
  const ap = new ClienteAbacatePayFalso();
  await conectar("perfil-1", entrada, deps(ap, porta));
  const pendente = await conectar("perfil-1", { verificar: true }, deps(ap, porta));
  assertEquals(pendente.corpo, { status: "testando" });
  ap.pagar(ap.cobrancas[0].id);
  const pago = await conectar("perfil-1", { verificar: true }, deps(ap, porta));
  assertEquals(pago.corpo, { status: "ativa" });
  assertEquals(estado.conexoes[0].status, "ativa");
});

Deno.test("E9: verificar exige a referência exata mesmo se a listagem incluir outro Pix pago", async () => {
  const { estado, porta } = bancoFalso();
  const ap = new ClienteAbacatePayFalso();
  await conectar("perfil-1", entrada, deps(ap, porta));
  const outro = await ap.criarCobrancaPix({
    valorCt: VALOR_PIX_TESTE_CT,
    descricao: "x",
    expiraEmSegundos: 600,
    referencia: "teste:outra-conexao",
  });
  ap.pagar(outro.id);
  ap.listarCobrancas = () => Promise.resolve(ap.cobrancas);
  const r = await conectar("perfil-1", { verificar: true }, deps(ap, porta));
  assertEquals(r.corpo, { status: "testando" });
  assertEquals(estado.conexoes[0].status, "testando");
});

Deno.test("nenhum console.* contém a chave", async () => {
  const capturado: string[] = [];
  const orig = { log: console.log, error: console.error, warn: console.warn, info: console.info };
  for (const k of ["log", "error", "warn", "info"] as const) {
    console[k] = (...a: unknown[]) => capturado.push(a.map(String).join(" "));
  }
  try {
    const { porta } = bancoFalso({ guardarConexao: () => Promise.reject(new Error("boom")) });
    const ap = new ClienteAbacatePayFalso();
    await conectar("perfil-1", entrada, deps(ap, porta));
    const { porta: p2 } = bancoFalso();
    ap.indisponivel = true;
    await conectar("perfil-1", entrada, deps(ap, p2));
  } finally {
    Object.assign(console, orig);
  }
  assert(!capturado.join("\n").includes(CHAVE));
});

Deno.test("handler: 401 sem JWT e 400 com corpo inválido", async () => {
  const { porta } = bancoFalso();
  const h = criarHandler({
    ...deps(new ClienteAbacatePayFalso(), porta),
    verificarJwt: (jwt) => Promise.resolve(jwt === "ok" ? "auth-1" : null),
  });
  const sem = await h(new Request("http://x", { method: "POST", body: "{}" }));
  assertEquals(sem.status, 401);
  const ruim = await h(
    new Request("http://x", { method: "POST", headers: { authorization: "Bearer ok" }, body: "x" }),
  );
  assertEquals(ruim.status, 400);
  const ok = await h(
    new Request("http://x", {
      method: "POST",
      headers: { authorization: "Bearer ok" },
      body: JSON.stringify(entrada),
    }),
  );
  assertEquals(ok.status, 200);
});
