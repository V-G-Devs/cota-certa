import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1";
import * as asn1js from "npm:asn1js@3";
import * as pkijs from "npm:pkijs@3";
import { carimbar, lerRespostaTsa, montarPedidoTsa, postTsaHttp } from "./tsa.ts";

const HASH_DO_FIXTURE = "b8d8e22f418de1df9bbf77ce58b63cb2f7334512d27eafe11d70c3528c2abcaa";
const respostaFixture = Deno.readFileSync(new URL("./fixtures/resposta.tsr", import.meta.url));

Deno.test("le resposta concedida e confere o imprint", () => {
  const r = lerRespostaTsa(respostaFixture);
  assertEquals(r.concedido, true);
  assertEquals(r.imprintHex, HASH_DO_FIXTURE);
  assertEquals(r.genTime instanceof Date && !Number.isNaN(r.genTime.getTime()), true);
});

Deno.test("pedido DER usa SHA-256 e o hash dado", () => {
  const der = montarPedidoTsa(HASH_DO_FIXTURE);
  const asn1 = asn1js.fromBER(der);
  assertEquals(asn1.offset !== -1, true);

  const req = new pkijs.TimeStampReq({ schema: asn1.result });
  assertEquals(req.messageImprint.hashAlgorithm.algorithmId, "2.16.840.1.101.3.4.2.1");
  const impBytes = new Uint8Array(req.messageImprint.hashedMessage.valueBlock.valueHexView);
  const impHex = Array.from(impBytes).map((b) => b.toString(16).padStart(2, "0")).join("");
  assertEquals(impHex, HASH_DO_FIXTURE);
  assertEquals(req.certReq, true);
  assertEquals(req.nonce !== undefined, true);
});

Deno.test("imprint diferente nao grava e marca falha", async () => {
  const gravados: string[] = [];
  const falhas: { id: string; erro: string }[] = [];

  await carimbar(
    [{ id: "c1", hash_ancorado_hex: "aa".repeat(32) }],
    {
      emissor: "tsa-teste",
      postTsa: () => Promise.resolve(respostaFixture),
      gravar: (id) => {
        gravados.push(id);
        return Promise.resolve();
      },
      falhar: (id, erro) => {
        falhas.push({ id, erro });
        return Promise.resolve();
      },
    },
  );

  assertEquals(gravados.length, 0);
  assertEquals(falhas.length, 1);
  assertEquals(falhas[0].id, "c1");
});

Deno.test("Review Focus 3: TSA fora do ar marca falha sem derrubar o lote e caminho feliz grava", async () => {
  const gravados: { id: string; emissor: string; tokenLen: number }[] = [];
  const falhas: string[] = [];

  let chamada = 0;
  await carimbar(
    [
      { id: "c-erro", hash_ancorado_hex: HASH_DO_FIXTURE },
      { id: "c-ok", hash_ancorado_hex: HASH_DO_FIXTURE },
    ],
    {
      emissor: "freetsa-teste",
      postTsa: () => {
        chamada++;
        if (chamada === 1) return Promise.reject(new Error("timeout"));
        return Promise.resolve(respostaFixture);
      },
      gravar: (id, emissor, token) => {
        gravados.push({ id, emissor, tokenLen: token.length });
        return Promise.resolve();
      },
      falhar: (id) => {
        falhas.push(id);
        return Promise.resolve();
      },
    },
  );

  assertEquals(falhas, ["c-erro"]);
  assertEquals(gravados.length, 1);
  assertEquals(gravados[0].id, "c-ok");
  assertEquals(gravados[0].emissor, "freetsa-teste");
  assertEquals(gravados[0].tokenLen, respostaFixture.length);
});

Deno.test("TSA que não responde: postTsaHttp desiste no tempo limite e o item vira falha", async () => {
  const fetchPendurado = (_url: string | URL | Request, init?: RequestInit) =>
    new Promise<Response>((_resolve, reject) => {
      init?.signal?.addEventListener("abort", () => reject(init.signal?.reason));
    });
  const inicio = Date.now();
  await assertRejects(
    () =>
      postTsaHttp(new Uint8Array([1, 2, 3]), {
        url: "https://tsa.invalido/",
        credencial: "",
        tempoLimiteMs: 50,
        fetch: fetchPendurado as typeof fetch,
      }),
    Error,
    "tsa_tempo_esgotado",
  );
  assert(Date.now() - inicio < 2000);
});

Deno.test("postTsaHttp manda o pedido DER, a credencial opcional e recusa HTTP de erro", async () => {
  const vistos: { headers: Headers; corpo: Uint8Array }[] = [];
  const fetchFalso = (_url: string | URL | Request, init?: RequestInit) => {
    vistos.push({ headers: new Headers(init?.headers), corpo: init?.body as Uint8Array });
    return Promise.resolve(new Response("x", { status: 503 }));
  };
  await assertRejects(
    () =>
      postTsaHttp(new Uint8Array([9]), {
        url: "https://tsa.invalido/",
        credencial: "Basic abc",
        tempoLimiteMs: 1000,
        fetch: fetchFalso as typeof fetch,
      }),
    Error,
    "tsa_http_503",
  );
  assertEquals(vistos[0].headers.get("content-type"), "application/timestamp-query");
  assertEquals(vistos[0].headers.get("authorization"), "Basic abc");
  assertEquals(vistos[0].corpo, new Uint8Array([9]));
});
