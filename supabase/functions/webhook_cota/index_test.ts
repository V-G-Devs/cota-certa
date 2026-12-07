import { assert, assertEquals } from "jsr:@std/assert@1";
import { ClienteAbacatePayFalso } from "../_shared/infra/abacatepay_falso.ts";
import { CHAVE_PUBLICA_HMAC_ABACATEPAY } from "../_shared/infra/webhook_abacatepay.ts";
import { type Entrada, type PortaWebhook, processarEntrada } from "./processar.ts";
import { criarHandler } from "./handler.ts";

const CON = "11111111-1111-4111-8111-111111111111";
const SEGREDO = "segredo_do_webhook_com_32_caracteres_ou_mais";

async function assinar(corpo: string) {
  const k = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(CHAVE_PUBLICA_HMAC_ABACATEPAY),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const s = new Uint8Array(await crypto.subtle.sign("HMAC", k, new TextEncoder().encode(corpo)));
  return btoa(String.fromCharCode(...s));
}

function evento(over: Record<string, unknown> = {}) {
  return JSON.stringify({
    id: "log_1",
    event: "transparent.completed",
    devMode: true,
    data: {
      transparent: { id: "pix_char_falso_1", amount: 5000, status: "PAID" },
      customer: { name: "Fulano", email: "f@x.com", taxId: "123" },
    },
    ...over,
  });
}

function cenario(ambiente: "dev" | "producao" = "dev") {
  const ordem: string[] = [];
  const entradas: Entrada[] = [];
  const marcadas: [string, string][] = [];
  const aplicados: unknown[][] = [];
  const ativadas: string[] = [];
  const agendados: string[] = [];
  const porta: PortaWebhook = {
    conexaoWebhook: (id) =>
      Promise.resolve(
        id === CON ? { ambiente, chave: "abc_dev_k", webhookSegredo: SEGREDO } : null,
      ),
    registrarEntrada: (e) => {
      ordem.push("persistiu");
      const ja = entradas.find((x) => x.eventoRef === e.eventoRef);
      if (ja) return Promise.resolve({ id: ja.id, nova: false, estado: ja.estado });
      const n: Entrada = {
        id: `ent-${entradas.length + 1}`,
        contaRef: e.contaRef,
        eventoRef: e.eventoRef,
        tipo: e.tipo,
        cobrancaRef: e.cobrancaRef,
        estado: "recebida",
        recebidaEm: "2026-12-29T12:00:00.000Z",
      };
      entradas.push(n);
      return Promise.resolve({ id: n.id, nova: true, estado: "recebida" });
    },
    lerEntrada: (id) => Promise.resolve(entradas.find((x) => x.id === id) ?? null),
    marcarEntrada: (id, estado) => {
      marcadas.push([id, estado]);
      return Promise.resolve();
    },
    ativarConexao: (id) => {
      ativadas.push(id);
      return Promise.resolve();
    },
    aplicarPagamento: (...a) => {
      aplicados.push(a);
      return Promise.resolve(a[1] === 5000 ? "confirmado" : "divergente");
    },
  };
  const ap = new ClienteAbacatePayFalso();
  const deps = { porta, clienteAbacatePay: () => ap };
  const handler = criarHandler({
    ...deps,
    chavePublicaHmac: CHAVE_PUBLICA_HMAC_ABACATEPAY,
    agendar: (id: string) => agendados.push(id),
  });
  return { ordem, entradas, marcadas, aplicados, ativadas, agendados, porta, ap, deps, handler };
}

async function req(
  corpo: string,
  o: { segredo?: string; assinatura?: string; conexao?: string } = {},
) {
  const q = `conexao=${o.conexao ?? CON}&webhookSecret=${encodeURIComponent(o.segredo ?? SEGREDO)}`;
  return new Request(`http://x/webhook_cota?${q}`, {
    method: "POST",
    body: corpo,
    headers: { "x-webhook-signature": o.assinatura ?? await assinar(corpo) },
  });
}

async function pagar(ap: ClienteAbacatePayFalso, valorCt = 5000, referencia = "pag-1") {
  const c = await ap.criarCobrancaPix({
    valorCt,
    descricao: "x",
    expiraEmSegundos: 600,
    referencia,
  });
  ap.pagar(c.id);
  return c.id;
}

Deno.test("segredo errado: 401 e corpo não é interpretado", async () => {
  const c = cenario();
  const r = await c.handler(await req("{não é json", { segredo: "errado" }));
  assertEquals(r.status, 401);
  assertEquals(c.entradas.length, 0);
});

/** Corpo que registra se foi lido: o handler não pode ler antes de conferir conexão e segredo. */
function corpoVigiado(bytes: number) {
  const vigia = { lido: false };
  const stream = new ReadableStream<Uint8Array>({
    pull(c) {
      vigia.lido = true;
      c.enqueue(new Uint8Array(bytes));
      c.close();
    },
  }, { highWaterMark: 0 });
  return { vigia, stream };
}

Deno.test("revisão E7: segredo errado responde 401 sem ler o corpo", async () => {
  const c = cenario();
  const { vigia, stream } = corpoVigiado(1024);
  const r = await c.handler(
    new Request(`http://x/webhook_cota?conexao=${CON}&webhookSecret=errado`, {
      method: "POST",
      body: stream,
    }),
  );
  assertEquals(r.status, 401);
  assertEquals(vigia.lido, false, "corpo não lido");
});

Deno.test("revisão E7: Content-Length acima do limite responde 413 sem ler o corpo", async () => {
  const c = cenario();
  const { vigia, stream } = corpoVigiado(10);
  const r = await c.handler(
    new Request(
      `http://x/webhook_cota?conexao=${CON}&webhookSecret=${encodeURIComponent(SEGREDO)}`,
      {
        method: "POST",
        body: stream,
        headers: { "content-length": String(10 * 1024 * 1024) },
      },
    ),
  );
  assertEquals(r.status, 413);
  assertEquals(vigia.lido, false);
});

Deno.test("revisão E7: corpo sem Content-Length maior que o limite para de ler e responde 413", async () => {
  const c = cenario();
  let lidos = 0;
  const stream = new ReadableStream<Uint8Array>({
    pull(ctl) {
      lidos += 16 * 1024;
      if (lidos > 1024 * 1024) ctl.close();
      else ctl.enqueue(new Uint8Array(16 * 1024));
    },
  });
  const r = await c.handler(
    new Request(
      `http://x/webhook_cota?conexao=${CON}&webhookSecret=${encodeURIComponent(SEGREDO)}`,
      {
        method: "POST",
        body: stream,
      },
    ),
  );
  assertEquals(r.status, 413);
  assert(lidos <= 128 * 1024, `leu ${lidos} bytes`);
});

Deno.test("conexão desconhecida: 401", async () => {
  const c = cenario();
  const r = await c.handler(
    await req(evento(), { conexao: "22222222-2222-4222-8222-222222222222" }),
  );
  assertEquals(r.status, 401);
});

Deno.test("assinatura inválida: 401", async () => {
  const c = cenario();
  const r = await c.handler(await req(evento(), { assinatura: "AAAA" }));
  assertEquals(r.status, 401);
  assertEquals(c.entradas.length, 0);
});

Deno.test("válido: persiste antes de responder 200 e agenda o processamento", async () => {
  const c = cenario();
  const r = await c.handler(await req(evento()));
  c.ordem.push("respondeu");
  assertEquals(r.status, 200);
  assertEquals(c.ordem, ["persistiu", "respondeu"]);
  assertEquals(c.agendados, ["ent-1"]);
  assertEquals(c.entradas[0].cobrancaRef, "pix_char_falso_1");
});

Deno.test("repetido: 200 sem novo processamento", async () => {
  const c = cenario();
  await c.handler(await req(evento()));
  const r = await c.handler(await req(evento()));
  assertEquals(r.status, 200);
  assertEquals(c.agendados.length, 1);
});

Deno.test("devMode em produção é ignorado sem persistir", async () => {
  const c = cenario("producao");
  const r = await c.handler(await req(evento()));
  assertEquals(r.status, 200);
  assertEquals(c.entradas.length, 0);
});

Deno.test("processar: PAID com valor certo aplica com o instante recebido (L-75)", async () => {
  const c = cenario();
  const id = await pagar(c.ap);
  await c.handler(await req(evento({ data: { transparent: { id } } })));
  assertEquals(await processarEntrada("ent-1", c.deps), "processada");
  assertEquals(c.aplicados[0], [id, 5000, 80, "2026-12-29T12:00:00.000Z", "ent-1"]);
  assertEquals(c.marcadas.at(-1), ["ent-1", "processada"]);
});

Deno.test("processar: cobrança não PAID na reconsulta não confirma", async () => {
  const c = cenario();
  const p = await c.ap.criarCobrancaPix({
    valorCt: 5000,
    descricao: "x",
    expiraEmSegundos: 600,
    referencia: "p",
  });
  await c.handler(await req(evento({ data: { transparent: { id: p.id } } })));
  assertEquals(await processarEntrada("ent-1", c.deps), "erro");
  assertEquals(c.aplicados.length, 0);
  assertEquals(c.marcadas.at(-1), ["ent-1", "erro"]);
});

Deno.test("processar: valor diferente vai para o banco, que marca divergente", async () => {
  const c = cenario();
  const id = await pagar(c.ap, 4000);
  await c.handler(await req(evento({ data: { transparent: { id } } })));
  assertEquals(await processarEntrada("ent-1", c.deps), "processada");
  assertEquals(c.aplicados[0][1], 4000);
});

Deno.test("processar: Pix de teste ativa a conexão", async () => {
  const c = cenario();
  const id = await pagar(c.ap, 100, `teste:${CON}`);
  await c.handler(await req(evento({ data: { transparent: { id } } })));
  assertEquals(await processarEntrada("ent-1", c.deps), "processada");
  assertEquals(c.ativadas, [CON]);
  assertEquals(c.aplicados.length, 0);
});

Deno.test("E9: Pix pago com a referência de teste e valor errado não ativa nem aplica pagamento", async () => {
  const c = cenario();
  const id = await pagar(c.ap, 101, `teste:${CON}`);
  await c.handler(await req(evento({ data: { transparent: { id } } })));
  assertEquals(await processarEntrada("ent-1", c.deps), "erro");
  assertEquals(c.ativadas, []);
  assertEquals(c.aplicados, []);
});

Deno.test("processar: provedor fora do ar marca erro para a reconciliação", async () => {
  const c = cenario();
  const id = await pagar(c.ap);
  await c.handler(await req(evento({ data: { transparent: { id } } })));
  c.ap.indisponivel = true;
  assertEquals(await processarEntrada("ent-1", c.deps), "erro");
  assertEquals(c.marcadas.at(-1), ["ent-1", "erro"]);
});

Deno.test("processar: outro tipo de evento é ignorado", async () => {
  const c = cenario();
  await c.handler(await req(evento({ id: "log_2", event: "transparent.refunded" })));
  assertEquals(await processarEntrada("ent-1", c.deps), "ignorada");
});
