import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { autorizar, criarHandler, ErroUpload } from "./autorizar.ts";

const BOLAO = "11111111-1111-4111-8111-111111111111";
const ATOR = "22222222-2222-4222-8222-222222222222";
const ARQ = "33333333-3333-4333-8333-333333333333";

Deno.test("rejeita image/heic com formato_nao_suportado", async () => {
  let chamouBanco = false;
  let chamouUrl = false;
  const err = await assertRejects(
    () =>
      autorizar(
        { bolao_id: BOLAO, mime: "image/heic", bytes: 1024 },
        ATOR,
        {
          autorizarNoBanco: () => {
            chamouBanco = true;
            return Promise.resolve();
          },
          criarUrl: () => {
            chamouUrl = true;
            return Promise.resolve({ signedUrl: "https://ex/u", token: "t" });
          },
          novoId: () => ARQ,
        },
      ),
    ErroUpload,
  );
  assertEquals(err.codigo, "formato_nao_suportado");
  assertEquals(chamouBanco, false);
  assertEquals(chamouUrl, false);
});

Deno.test("rejeita 16 MiB com arquivo_grande_demais", async () => {
  let chamouUrl = false;
  const err = await assertRejects(
    () =>
      autorizar(
        { bolao_id: BOLAO, mime: "image/jpeg", bytes: 16 * 1024 * 1024 },
        ATOR,
        {
          autorizarNoBanco: () => Promise.resolve(),
          criarUrl: () => {
            chamouUrl = true;
            return Promise.resolve({ signedUrl: "https://ex/u", token: "t" });
          },
          novoId: () => ARQ,
        },
      ),
    ErroUpload,
  );
  assertEquals(err.codigo, "arquivo_grande_demais");
  assertEquals(chamouUrl, false);
});

Deno.test("JPEG de 2 MiB gera path <bolao>/<id>.jpg e chama criarUrl uma vez", async () => {
  const caminhos: string[] = [];
  const res = await autorizar(
    { bolao_id: BOLAO, mime: "image/jpeg", bytes: 2 * 1024 * 1024 },
    ATOR,
    {
      autorizarNoBanco: (bolaoId, ator) => {
        assertEquals(bolaoId, BOLAO);
        assertEquals(ator, ATOR);
        return Promise.resolve();
      },
      criarUrl: (path) => {
        caminhos.push(path);
        return Promise.resolve({ signedUrl: "https://storage.local/signed", token: "tok-1" });
      },
      novoId: () => ARQ,
    },
  );
  assertEquals(res.arquivo_id, ARQ);
  assertEquals(res.path, `${BOLAO}/${ARQ}.jpg`);
  assertEquals(res.signed_url, "https://storage.local/signed");
  assertEquals(res.token, "tok-1");
  assertEquals(caminhos, [`${BOLAO}/${ARQ}.jpg`]);
});

Deno.test("banco que lanca sem_permissao rejeita com esse codigo e nao cria URL", async () => {
  let chamouUrl = false;
  const err = await assertRejects(
    () =>
      autorizar(
        { bolao_id: BOLAO, mime: "image/png", bytes: 100_000 },
        ATOR,
        {
          autorizarNoBanco: () => Promise.reject(new ErroUpload("sem_permissao")),
          criarUrl: () => {
            chamouUrl = true;
            return Promise.resolve({ signedUrl: "https://ex/u", token: "t" });
          },
          novoId: () => ARQ,
        },
      ),
    ErroUpload,
  );
  assertEquals(err.codigo, "sem_permissao");
  assertEquals(chamouUrl, false);
});

Deno.test("handler HTTP mapeia 200, 400, 401, 403 e 409", async () => {
  let erroBanco: ErroUpload | null = null;
  const handler = criarHandler({
    resolverAtor: (jwt) => Promise.resolve(jwt === "jwt-ok" ? ATOR : null),
    autorizarNoBanco: () => erroBanco ? Promise.reject(erroBanco) : Promise.resolve(),
    criarUrl: (path) => Promise.resolve({ signedUrl: `https://ex/${path}`, token: "tok" }),
    novoId: () => ARQ,
  });

  // 401 sem token
  const r401 = await handler(
    new Request("http://localhost/autorizar_upload", { method: "POST", body: "{}" }),
  );
  assertEquals(r401.status, 401);

  // 400 formato invalido
  const r400 = await handler(
    new Request("http://localhost/autorizar_upload", {
      method: "POST",
      headers: { Authorization: "Bearer jwt-ok", "Content-Type": "application/json" },
      body: JSON.stringify({ bolao_id: BOLAO, mime: "image/heic", bytes: 500 }),
    }),
  );
  assertEquals(r400.status, 400);
  assertEquals((await r400.json()).codigo, "formato_nao_suportado");

  // 403 sem_permissao
  erroBanco = new ErroUpload("sem_permissao");
  const r403 = await handler(
    new Request("http://localhost/autorizar_upload", {
      method: "POST",
      headers: { Authorization: "Bearer jwt-ok", "Content-Type": "application/json" },
      body: JSON.stringify({ bolao_id: BOLAO, mime: "image/webp", bytes: 500 }),
    }),
  );
  assertEquals(r403.status, 403);
  assertEquals((await r403.json()).codigo, "sem_permissao");

  // 409 lista_nao_selada
  erroBanco = new ErroUpload("lista_nao_selada");
  const r409 = await handler(
    new Request("http://localhost/autorizar_upload", {
      method: "POST",
      headers: { Authorization: "Bearer jwt-ok", "Content-Type": "application/json" },
      body: JSON.stringify({ bolao_id: BOLAO, mime: "image/jpeg", bytes: 500 }),
    }),
  );
  assertEquals(r409.status, 409);
  assertEquals((await r409.json()).codigo, "lista_nao_selada");

  // 200 ok
  erroBanco = null;
  const r200 = await handler(
    new Request("http://localhost/autorizar_upload", {
      method: "POST",
      headers: { Authorization: "Bearer jwt-ok", "Content-Type": "application/json" },
      body: JSON.stringify({ bolao_id: BOLAO, mime: "image/jpeg", bytes: 500 }),
    }),
  );
  assertEquals(r200.status, 200);
  const corpo = await r200.json();
  assertEquals(corpo.path, `${BOLAO}/${ARQ}.jpg`);
  assertEquals(corpo.token, "tok");
});

Deno.test("F12.3: aceita categorias comprovante_resgate e comprovante_repasse inclusive PDF", async () => {
  const categorias: string[] = [];
  const buckets: string[] = [];
  const resResgate = await autorizar(
    {
      bolao_id: BOLAO,
      categoria: "comprovante_resgate",
      mime: "application/pdf",
      bytes: 50_000,
    },
    ATOR,
    {
      autorizarNoBanco: (_bolaoId, _ator, categoria) => {
        categorias.push(categoria);
        return Promise.resolve();
      },
      criarUrl: (path, bucket) => {
        buckets.push(bucket);
        return Promise.resolve({ signedUrl: `https://ex/${bucket}/${path}`, token: "tok-r" });
      },
      novoId: () => ARQ,
    },
  );
  assertEquals(resResgate.path, `${BOLAO}/${ARQ}.pdf`);
  assertEquals(categorias, ["comprovante_resgate"]);
  assertEquals(buckets, ["comprovantes-resgate"]);

  const resRepasse = await autorizar(
    {
      bolao_id: BOLAO,
      categoria: "comprovante_repasse",
      mime: "image/png",
      bytes: 20_000,
    },
    ATOR,
    {
      autorizarNoBanco: (_bolaoId, _ator, categoria) => {
        categorias.push(categoria);
        return Promise.resolve();
      },
      criarUrl: (path, bucket) => {
        buckets.push(bucket);
        return Promise.resolve({ signedUrl: `https://ex/${bucket}/${path}`, token: "tok-p" });
      },
      novoId: () => ARQ,
    },
  );
  assertEquals(resRepasse.path, `${BOLAO}/${ARQ}.png`);
  assertEquals(categorias, ["comprovante_resgate", "comprovante_repasse"]);
  assertEquals(buckets, ["comprovantes-resgate", "comprovantes-repasse"]);
});

Deno.test("F12.3: rejeita categoria desconhecida com campo_invalido", async () => {
  const err = await assertRejects(
    () =>
      autorizar(
        {
          bolao_id: BOLAO,
          categoria: "invalida" as never,
          mime: "image/jpeg",
          bytes: 100,
        },
        ATOR,
        {
          autorizarNoBanco: () => Promise.resolve(),
          criarUrl: () => Promise.resolve({ signedUrl: "https://ex/u", token: "t" }),
          novoId: () => ARQ,
        },
      ),
    ErroUpload,
  );
  assertEquals(err.codigo, "campo_invalido");
});
