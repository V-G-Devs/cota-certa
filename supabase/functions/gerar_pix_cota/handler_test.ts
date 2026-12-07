import { assertEquals } from "jsr:@std/assert@1";
import { montarBrCode } from "../_shared/dominio/pix_brcode.ts";
import { criarHandler } from "./handler.ts";
import { type CodigoErroCobranca, ErroCobranca } from "./automatico.ts";

Deno.test("401 sem JWT", async () => {
  const handler = criarHandler({
    verificarJwt: () => Promise.resolve(null),
    chamarRpc: () => Promise.reject(new Error("nao deveria chamar")),
  });
  const res = await handler(
    new Request("http://local/gerar_pix_cota", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ reserva_id: "r1", chave_repeticao: "k1" }),
    }),
  );
  assertEquals(res.status, 401);
  assertEquals(await res.json(), { codigo: "nao_autenticado" });
});

Deno.test("200 devolve br_code igual a montarBrCode e oculta chave em claro", async () => {
  const dadosRpc = {
    pagamento_id: "p1",
    txid: "FIRMA26C07",
    valor_ct: 5000,
    chave: "+5511987654321",
    nome_recebedor: "Carlos A. Silva",
    mascara_chave: "(11) *****-4321",
    expira_em: "2099-12-30T21:00:00Z",
    estado: "aguardando",
    reutilizado: false,
    aviso_chave_pendente: null,
  };
  const handler = criarHandler({
    verificarJwt: (jwt) => Promise.resolve(jwt === "ok" ? "auth-1" : null),
    chamarRpc: () => Promise.resolve(dadosRpc),
  });
  const res = await handler(
    new Request("http://local/gerar_pix_cota", {
      method: "POST",
      headers: {
        authorization: "Bearer ok",
        "content-type": "application/json",
      },
      body: JSON.stringify({ reserva_id: "r1", chave_repeticao: "k1" }),
    }),
  );
  assertEquals(res.status, 200);
  const corpo = await res.json();
  const esperado = montarBrCode({
    chave: "+5511987654321",
    nomeRecebedor: "Carlos A. Silva",
    cidade: "BRASIL",
    valorCt: 5000,
    txid: "FIRMA26C07",
  });
  assertEquals(corpo.br_code, esperado);
  assertEquals(corpo.chave, undefined);
  assertEquals(corpo.pagamento_id, "p1");
  assertEquals(corpo.mascara_chave, "(11) *****-4321");
});

Deno.test("erro P0001 reserva_nao_ativa vira 409", async () => {
  const handler = criarHandler({
    verificarJwt: () => Promise.resolve("auth-1"),
    chamarRpc: () => Promise.reject({ code: "P0001", message: "reserva_nao_ativa" }),
  });
  const res = await handler(
    new Request("http://local/gerar_pix_cota", {
      method: "POST",
      headers: {
        authorization: "Bearer ok",
        "content-type": "application/json",
      },
      body: JSON.stringify({ reserva_id: "r1", chave_repeticao: "k1" }),
    }),
  );
  assertEquals(res.status, 409);
  assertEquals(await res.json(), { codigo: "reserva_nao_ativa" });
});

Deno.test("erro P0001 sem_permissao vira 403 e reserva_inexistente vira 404", async () => {
  const h403 = criarHandler({
    verificarJwt: () => Promise.resolve("auth-1"),
    chamarRpc: () => Promise.reject({ code: "P0001", message: "sem_permissao" }),
  });
  const r403 = await h403(
    new Request("http://local/gerar_pix_cota", {
      method: "POST",
      headers: { authorization: "Bearer ok", "content-type": "application/json" },
      body: JSON.stringify({ reserva_id: "r1" }),
    }),
  );
  assertEquals(r403.status, 403);
  assertEquals(await r403.json(), { codigo: "sem_permissao" });

  const h404 = criarHandler({
    verificarJwt: () => Promise.resolve("auth-1"),
    chamarRpc: () => Promise.reject({ code: "P0001", message: "reserva_inexistente" }),
  });
  const r404 = await h404(
    new Request("http://local/gerar_pix_cota", {
      method: "POST",
      headers: { authorization: "Bearer ok", "content-type": "application/json" },
      body: JSON.stringify({ reserva_id: "r1" }),
    }),
  );
  assertEquals(r404.status, 404);
  assertEquals(await r404.json(), { codigo: "reserva_inexistente" });
});

// F16.5: ramo automático (beta). Sem a dependência, ou com modo simples (null), nada muda.
const dadosRpcF16 = {
  pagamento_id: "p1",
  txid: "FIRMA26C07",
  valor_ct: 5000,
  chave: "+5511987654321",
  nome_recebedor: "Carlos A. Silva",
  mascara_chave: "(11) *****-4321",
  expira_em: "2099-12-30T21:00:00Z",
  estado: "aguardando",
  modo_pix: "automatico",
  aviso_chave_pendente: null,
};
const pedidoF16 = () =>
  new Request("http://local/gerar_pix_cota", {
    method: "POST",
    headers: { authorization: "Bearer ok", "content-type": "application/json" },
    body: JSON.stringify({ reserva_id: "r1" }),
  });

Deno.test("automático: devolve o BR Code da cobrança do AbacatePay e o aviso do recebedor", async () => {
  const handler = criarHandler({
    verificarJwt: () => Promise.resolve("auth-1"),
    chamarRpc: () => Promise.resolve(dadosRpcF16),
    cobrancaAutomatica: (id) =>
      Promise.resolve(
        id === "p1"
          ? {
            brCode: "000201ABACATE",
            brCodeBase64: "data:image/png;base64,AA",
            expiraEm: "2099-12-30T20:59:00Z",
            recebedor: "Carlos A. Silva",
            aviso: "Confira no seu banco se o nome do recebedor é este antes de confirmar",
          }
          : null,
      ),
  });
  const res = await handler(pedidoF16());
  assertEquals(res.status, 200);
  const corpo = await res.json();
  assertEquals(corpo.modo, "automatico");
  assertEquals(corpo.br_code, "000201ABACATE");
  assertEquals(corpo.br_code_base64, "data:image/png;base64,AA");
  assertEquals(corpo.expira_em, "2099-12-30T20:59:00Z");
  assertEquals(corpo.aviso_recebedor.startsWith("Confira no seu banco"), true);
  assertEquals(corpo.mascara_chave, undefined, "no automático não há chave do organizador");
});

Deno.test("automático: modo simples (null) segue o fluxo da F06", async () => {
  const handler = criarHandler({
    verificarJwt: () => Promise.resolve("auth-1"),
    chamarRpc: () => Promise.resolve(dadosRpcF16),
    cobrancaAutomatica: () => Promise.resolve(null),
  });
  const corpo = await (await handler(pedidoF16())).json();
  assertEquals(corpo.modo, "simples");
  assertEquals(corpo.mascara_chave, "(11) *****-4321");
});

Deno.test("automático: erros viram códigos claros", async () => {
  const casos: [string, number][] = [
    ["recurso_desligado", 403],
    ["conexao_inativa", 409],
    ["abacatepay_indisponivel", 503],
    ["reserva_quase_vencida", 409],
  ];
  for (const [codigo, status] of casos) {
    const handler = criarHandler({
      verificarJwt: () => Promise.resolve("auth-1"),
      chamarRpc: () => Promise.resolve(dadosRpcF16),
      cobrancaAutomatica: () => Promise.reject(new ErroCobranca(codigo as CodigoErroCobranca)),
    });
    const res = await handler(pedidoF16());
    assertEquals([res.status, await res.json()], [status, { codigo }]);
  }
});

Deno.test("automático: bolão simples nem consulta o ramo automático (sem conexão extra)", async () => {
  let chamou = false;
  const handler = criarHandler({
    verificarJwt: () => Promise.resolve("auth-1"),
    chamarRpc: () => Promise.resolve({ ...dadosRpcF16, modo_pix: "simples" }),
    cobrancaAutomatica: () => {
      chamou = true;
      return Promise.resolve(null);
    },
  });
  assertEquals((await handler(pedidoF16())).status, 200);
  assertEquals(chamou, false);
});
