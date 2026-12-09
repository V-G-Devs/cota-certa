import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1";
import * as asn1js from "npm:asn1js@3";
import * as pkijs from "npm:pkijs@3";
import {
  carimbar,
  carimbarItem,
  lerRaizesPem,
  lerRespostaTsa,
  montarPedidoTsa,
  postTsaHttp,
  verificarAssinaturaTsa,
} from "./tsa.ts";

const HASH_DO_FIXTURE = "b8d8e22f418de1df9bbf77ce58b63cb2f7334512d27eafe11d70c3528c2abcaa";
const respostaFixture = Deno.readFileSync(new URL("./fixtures/resposta.tsr", import.meta.url));
// TSA de teste local: mesma hash, com nonce e certificado emitido por raiz_teste.pem (fixtures/LEIAME.md).
const respostaNonce = Deno.readFileSync(new URL("./fixtures/resposta_nonce.tsr", import.meta.url));
const NONCE_DO_FIXTURE = Uint8Array.from([0x0b, 0x84, 0x14, 0x42, 0x2f, 0xe7, 0x8a, 0x59]);
const raizTeste = lerRaizesPem(
  Deno.readTextFileSync(new URL("./fixtures/raiz_teste.pem", import.meta.url)),
);
const outraRaiz = lerRaizesPem(
  Deno.readTextFileSync(new URL("./fixtures/outra_raiz.pem", import.meta.url)),
);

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
      novoNonce: () => NONCE_DO_FIXTURE,
      postTsa: () => {
        chamada++;
        if (chamada === 1) return Promise.reject(new Error("timeout"));
        return Promise.resolve(respostaNonce);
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
  assertEquals(gravados[0].tokenLen, respostaNonce.length);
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

/** Executa um item de carimbo contra uma resposta fixa e devolve o desfecho. */
async function desfecho(
  resposta: Uint8Array,
  opcoes: { nonce?: Uint8Array; raizes?: ReturnType<typeof lerRaizesPem> } = {},
): Promise<string> {
  let saida = "";
  await carimbarItem({ id: "c", hash_ancorado_hex: HASH_DO_FIXTURE }, {
    emissor: "tsa-teste",
    novoNonce: () => opcoes.nonce ?? NONCE_DO_FIXTURE,
    raizes: opcoes.raizes,
    postTsa: () => Promise.resolve(resposta),
    gravar: () => {
      saida = "gravado";
      return Promise.resolve();
    },
    falhar: (_id, erro) => {
      saida = `falha:${erro}`;
      return Promise.resolve();
    },
  });
  return saida;
}

Deno.test("lerRespostaTsa devolve o nonce do token", () => {
  assertEquals(lerRespostaTsa(respostaNonce).nonceHex, "0b8414422fe78a59");
  assertEquals(lerRespostaTsa(respostaFixture).nonceHex, null);
});

Deno.test("pedido leva o nonce dado em INTEGER positivo", () => {
  const req = new pkijs.TimeStampReq({
    schema: asn1js.fromBER(montarPedidoTsa(HASH_DO_FIXTURE, NONCE_DO_FIXTURE)).result,
  });
  const n = Array.from(
    new Uint8Array(req.nonce!.valueBlock.valueHexView),
    (b) => b.toString(16).padStart(2, "0"),
  )
    .join("");
  assertEquals(n, "0b8414422fe78a59");
});

Deno.test("token com o nonce enviado, imprint certo e assinatura válida é gravado", async () => {
  assertEquals(await desfecho(respostaNonce), "gravado");
});

Deno.test("nonce diferente do enviado: não grava (resposta repetida ou de outro pedido)", async () => {
  assertEquals(
    await desfecho(respostaNonce, { nonce: Uint8Array.from([1, 2, 3, 4, 5, 6, 7, 8]) }),
    "falha:nonce_divergente",
  );
});

Deno.test("token sem nonce quando o pedido levou nonce: não grava", async () => {
  assertEquals(await desfecho(respostaFixture), "falha:nonce_divergente");
});

Deno.test("assinatura do token adulterada: não grava", async () => {
  const resp = new pkijs.TimeStampResp({ schema: asn1js.fromBER(respostaNonce).result });
  const ci = new pkijs.ContentInfo({ schema: resp.timeStampToken!.toSchema() });
  const sd = new pkijs.SignedData({ schema: ci.content });
  const assinatura = new Uint8Array(sd.signerInfos[0].signature.valueBlock.valueHexView);
  assinatura[10] ^= 0xff;
  sd.signerInfos[0].signature = new asn1js.OctetString({ valueHex: assinatura });
  resp.timeStampToken = new pkijs.ContentInfo({
    contentType: ci.contentType,
    content: sd.toSchema(true),
  });
  const adulterada = new Uint8Array(resp.toSchema().toBER(false));
  assertEquals(await verificarAssinaturaTsa(adulterada, []), false);
  assertEquals(await desfecho(adulterada), "falha:assinatura_invalida");
});

Deno.test("cadeia: com raiz configurada só aceita TSA emitido por ela", async () => {
  assertEquals(await verificarAssinaturaTsa(respostaNonce, raizTeste), true);
  assertEquals(await verificarAssinaturaTsa(respostaNonce, outraRaiz), false);
  assertEquals(await desfecho(respostaNonce, { raizes: raizTeste }), "gravado");
  assertEquals(await desfecho(respostaNonce, { raizes: outraRaiz }), "falha:assinatura_invalida");
});

Deno.test("token real de TSA público tem assinatura válida pelo certificado embutido", async () => {
  assertEquals(await verificarAssinaturaTsa(respostaFixture, []), true);
});

// Token real da DigiCert (timestamp.digicert.com, 09/12/2026). Ele traz a "Trusted Root G4" em versão
// cruzada, emitida pela "Assured ID Root CA"; a raiz confiável configurada é a G4 autoassinada.
const respostaDigicert = Deno.readFileSync(
  new URL("./fixtures/resposta_digicert.tsr", import.meta.url),
);
const raizDigicertG4 = lerRaizesPem(
  Deno.readTextFileSync(new URL("./fixtures/raiz_digicert_g4.pem", import.meta.url)),
);

Deno.test("cadeia DigiCert: aceita só com a G4 autoassinada, apesar da G4 cruzada no token", async () => {
  assertEquals(await verificarAssinaturaTsa(respostaDigicert, raizDigicertG4), true);
  assertEquals(await verificarAssinaturaTsa(respostaDigicert, outraRaiz), false);
  assertEquals(await verificarAssinaturaTsa(respostaDigicert, raizTeste), false);
});
