import { assertEquals } from "jsr:@std/assert@1";
import { montarBrCode } from "../_shared/dominio/pix_brcode.ts";
import { criarHandler } from "./handler.ts";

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
