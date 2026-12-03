import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { sha256Hex } from "../_shared/dominio/hash.ts";
import { ErroPublicacao, publicar, type RegistroBilhete } from "./publicar.ts";

const fixtureJpg = Deno.readFileSync(new URL("./fixtures/bilhete.jpg", import.meta.url));
const BOLAO = "11111111-1111-4111-8111-111111111111";
const ARQ = "33333333-3333-4333-8333-333333333333";
const ATOR = "22222222-2222-4222-8222-222222222222";
const JOGO1 = "44444444-4444-4444-8444-444444444444";
const PATH = `${BOLAO}/${ARQ}.jpg`;
const AREA = { x: 0.25, y: 0.375, largura: 0.5, altura: 0.375 };

Deno.test("Review Focus 2: hash_divergente apaga objeto e nao chama registrar", async () => {
  const apagados: string[] = [];
  let chamouRegistrar = false;

  const err = await assertRejects(
    () =>
      publicar(
        {
          bolao_id: BOLAO,
          arquivo_id: ARQ,
          path: PATH,
          sha256_cliente: "0".repeat(64),
          jogo_ids: [JOGO1],
          origem_captura: "galeria",
          area_codigo: AREA,
        },
        ATOR,
        {
          baixar: () => Promise.resolve(fixtureJpg),
          apagar: (p) => {
            apagados.push(p);
            return Promise.resolve();
          },
          enviarPublico: () => Promise.resolve(),
          registrar: () => {
            chamouRegistrar = true;
            return Promise.resolve({
              bilhete_id: "b1",
              recebido_em: "2026-12-31T15:00:00Z",
              classificacao: "no_prazo",
              evento_seq: 1,
              duplicado: false,
            });
          },
        },
      ),
    ErroPublicacao,
  );

  assertEquals(err.codigo, "hash_divergente");
  assertEquals(apagados, [PATH]);
  assertEquals(chamouRegistrar, false);
});

Deno.test("formato invalido pelos bytes apaga objeto e rejeita formato_nao_suportado", async () => {
  const apagados: string[] = [];
  const gif = new TextEncoder().encode("GIF89a\x01\x00\x01\x00");
  const hashGif = await sha256Hex(gif);

  const err = await assertRejects(
    () =>
      publicar(
        {
          bolao_id: BOLAO,
          arquivo_id: ARQ,
          path: PATH,
          sha256_cliente: hashGif,
          jogo_ids: [JOGO1],
          origem_captura: null,
          area_codigo: AREA,
        },
        ATOR,
        {
          baixar: () => Promise.resolve(gif),
          apagar: (p) => {
            apagados.push(p);
            return Promise.resolve();
          },
          enviarPublico: () => Promise.resolve(),
          registrar: () => {
            throw new Error("nao deveria registrar");
          },
        },
      ),
    ErroPublicacao,
  );

  assertEquals(err.codigo, "formato_nao_suportado");
  assertEquals(apagados, [PATH]);
});

Deno.test("caminho feliz confere hash no servidor, envia borrada e chama registrar", async () => {
  const hashEsperado = await sha256Hex(fixtureJpg);
  const enviadosPublico: { path: string; bytes: Uint8Array }[] = [];
  const registros: RegistroBilhete[] = [];

  const res = await publicar(
    {
      bolao_id: BOLAO,
      arquivo_id: ARQ,
      path: PATH,
      sha256_cliente: hashEsperado,
      jogo_ids: [JOGO1],
      origem_captura: "camera",
      area_codigo: AREA,
    },
    ATOR,
    {
      baixar: () => Promise.resolve(fixtureJpg),
      apagar: () => Promise.resolve(),
      enviarPublico: (path, bytes) => {
        enviadosPublico.push({ path, bytes });
        return Promise.resolve();
      },
      registrar: (args) => {
        registros.push(args);
        return Promise.resolve({
          bilhete_id: "55555555-5555-4555-8555-555555555555",
          recebido_em: "2026-12-31T15:00:00Z",
          classificacao: "no_prazo",
          evento_seq: 10,
          duplicado: false,
        });
      },
    },
  );

  assertEquals(res.classificacao, "no_prazo");
  assertEquals(res.duplicado, false);
  assertEquals(enviadosPublico.length, 1);
  assertEquals(enviadosPublico[0].path, `${BOLAO}/${ARQ}.jpg`);
  assertEquals(registros.length, 1);
  assertEquals(registros[0].hash_hex, hashEsperado);
  assertEquals(registros[0].original.hash_hex, hashEsperado);
  assertEquals(registros[0].redigido.storage_key, `${BOLAO}/${ARQ}.jpg`);
  assertEquals(registros[0].redigido.bucket, "bilhetes-publicos");
  assertEquals(registros[0].origem_captura, "camera");
});

Deno.test("rejeita sem area_codigo valida com area_codigo_obrigatoria", async () => {
  const hashEsperado = await sha256Hex(fixtureJpg);
  const err = await assertRejects(
    () =>
      publicar(
        {
          bolao_id: BOLAO,
          arquivo_id: ARQ,
          path: PATH,
          sha256_cliente: hashEsperado,
          jogo_ids: [JOGO1],
          origem_captura: null,
          area_codigo: { x: 0, y: 0, largura: 0, altura: 0.2 },
        },
        ATOR,
        {
          baixar: () => Promise.resolve(fixtureJpg),
          apagar: () => Promise.resolve(),
          enviarPublico: () => Promise.resolve(),
          registrar: () => {
            throw new Error("nao deveria registrar");
          },
        },
      ),
    ErroPublicacao,
  );
  assertEquals(err.codigo, "area_codigo_obrigatoria");
});
