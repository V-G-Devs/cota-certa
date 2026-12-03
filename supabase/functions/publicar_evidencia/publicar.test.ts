import { assertEquals, assertNotEquals, assertRejects } from "jsr:@std/assert@1";
import { sha256Hex } from "../_shared/dominio/hash.ts";
import {
  type DepsPublicar,
  ErroPublicacao,
  type PedidoPublicar,
  publicar,
  type RegistroBilhete,
  type ResultadoBilhete,
} from "./publicar.ts";
import { cabecalhoJpeg } from "./teste_apoio.ts";

const fixtureJpg = Deno.readFileSync(new URL("./fixtures/bilhete.jpg", import.meta.url));
const BOLAO = "11111111-1111-4111-8111-111111111111";
const ARQ = "33333333-3333-4333-8333-333333333333";
const RED = "66666666-6666-4666-8666-666666666666";
const ATOR = "22222222-2222-4222-8222-222222222222";
const JOGO1 = "44444444-4444-4444-8444-444444444444";
const PATH = `${BOLAO}/${ARQ}.jpg`;
const PATH_PUBLICO = `${BOLAO}/${RED}.jpg`;
const AREA = { x: 0.25, y: 0.375, largura: 0.5, altura: 0.375 };

const OK: ResultadoBilhete = {
  bilhete_id: "55555555-5555-4555-8555-555555555555",
  recebido_em: "2026-12-31T15:00:00Z",
  classificacao: "no_prazo",
  evento_seq: 10,
  duplicado: false,
};

type Rastro = {
  baixados: string[];
  apagados: string[];
  apagadosPublico: string[];
  enviadosPublico: string[];
  registros: RegistroBilhete[];
};

function falsos(sobrescrever: Partial<DepsPublicar> = {}): { deps: DepsPublicar; rastro: Rastro } {
  const rastro: Rastro = {
    baixados: [],
    apagados: [],
    apagadosPublico: [],
    enviadosPublico: [],
    registros: [],
  };
  const deps: DepsPublicar = {
    autorizarNoBanco: () => Promise.resolve(),
    originalRegistrado: () => Promise.resolve(false),
    baixar: (p) => {
      rastro.baixados.push(p);
      return Promise.resolve(fixtureJpg);
    },
    apagar: (p) => {
      rastro.apagados.push(p);
      return Promise.resolve();
    },
    apagarPublico: (p) => {
      rastro.apagadosPublico.push(p);
      return Promise.resolve();
    },
    enviarPublico: (p) => {
      rastro.enviadosPublico.push(p);
      return Promise.resolve();
    },
    registrar: (args) => {
      rastro.registros.push(args);
      return Promise.resolve(OK);
    },
    novoId: () => RED,
    ...sobrescrever,
  };
  return { deps, rastro };
}

async function pedido(extra: Partial<PedidoPublicar> = {}): Promise<PedidoPublicar> {
  return {
    bolao_id: BOLAO,
    arquivo_id: ARQ,
    path: PATH,
    sha256_cliente: await sha256Hex(fixtureJpg),
    jogo_ids: [JOGO1],
    origem_captura: "galeria",
    area_codigo: AREA,
    ...extra,
  };
}

Deno.test("Review Focus 2: hash_divergente apaga objeto e nao chama registrar", async () => {
  const { deps, rastro } = falsos();
  const err = await assertRejects(
    async () => publicar(await pedido({ sha256_cliente: "0".repeat(64) }), ATOR, deps),
    ErroPublicacao,
  );
  assertEquals(err.codigo, "hash_divergente");
  assertEquals(rastro.apagados, [PATH]);
  assertEquals(rastro.registros.length, 0);
});

Deno.test("formato invalido pelos bytes apaga objeto e rejeita formato_nao_suportado", async () => {
  const gif = new TextEncoder().encode("GIF89a\x01\x00\x01\x00");
  const { deps, rastro } = falsos({ baixar: () => Promise.resolve(gif) });
  const err = await assertRejects(
    async () => publicar(await pedido({ sha256_cliente: await sha256Hex(gif) }), ATOR, deps),
    ErroPublicacao,
  );
  assertEquals(err.codigo, "formato_nao_suportado");
  assertEquals(rastro.apagados, [PATH]);
  assertEquals(rastro.registros.length, 0);
});

Deno.test("caminho feliz confere hash no servidor, envia borrada e chama registrar", async () => {
  const { deps, rastro } = falsos();
  const hashEsperado = await sha256Hex(fixtureJpg);
  const res = await publicar(await pedido({ origem_captura: "camera" }), ATOR, deps);

  assertEquals(res.classificacao, "no_prazo");
  assertEquals(res.duplicado, false);
  assertEquals(rastro.enviadosPublico, [PATH_PUBLICO]);
  assertEquals(rastro.registros.length, 1);
  const r = rastro.registros[0];
  assertEquals(r.hash_hex, hashEsperado);
  assertEquals(r.original.hash_hex, hashEsperado);
  assertEquals(r.original.storage_key, PATH);
  assertEquals(r.redigido.arquivo_id, RED);
  assertEquals(r.redigido.storage_key, PATH_PUBLICO);
  assertEquals(r.redigido.bucket, "bilhetes-publicos");
  assertEquals(r.origem_captura, "camera");
  assertEquals(rastro.apagados, []);
});

Deno.test("versao borrada tem caminho proprio, diferente do original (storage_key unico)", async () => {
  const { deps, rastro } = falsos();
  await publicar(await pedido(), ATOR, deps);
  assertNotEquals(
    rastro.registros[0].redigido.storage_key,
    rastro.registros[0].original.storage_key,
  );
});

Deno.test("rejeita sem area_codigo valida com area_codigo_obrigatoria", async () => {
  const { deps, rastro } = falsos();
  const err = await assertRejects(
    async () =>
      publicar(await pedido({ area_codigo: { x: 0, y: 0, largura: 0, altura: 0.2 } }), ATOR, deps),
    ErroPublicacao,
  );
  assertEquals(err.codigo, "area_codigo_obrigatoria");
  assertEquals(rastro.registros.length, 0);
});

Deno.test("sem papel no bolao: sem_permissao antes de baixar ou apagar qualquer objeto", async () => {
  const { deps, rastro } = falsos({
    autorizarNoBanco: () => Promise.reject(new ErroPublicacao("sem_permissao")),
  });
  const err = await assertRejects(
    async () => publicar(await pedido({ sha256_cliente: "0".repeat(64) }), ATOR, deps),
    ErroPublicacao,
  );
  assertEquals(err.codigo, "sem_permissao");
  assertEquals(rastro.baixados, []);
  assertEquals(rastro.apagados, []);
});

Deno.test("original ja registrado num bilhete nunca e apagado, mesmo com hash errado", async () => {
  const { deps, rastro } = falsos({ originalRegistrado: () => Promise.resolve(true) });
  const err = await assertRejects(
    async () => publicar(await pedido({ sha256_cliente: "0".repeat(64) }), ATOR, deps),
    ErroPublicacao,
  );
  assertEquals(err.codigo, "hash_divergente");
  assertEquals(rastro.apagados, []);
});

Deno.test("reenvio da mesma foto (duplicado) apaga o original novo e a borrada nova", async () => {
  const { deps, rastro } = falsos({
    registrar: () => Promise.resolve({ ...OK, duplicado: true }),
  });
  const res = await publicar(await pedido(), ATOR, deps);
  assertEquals(res.duplicado, true);
  assertEquals(rastro.apagados, [PATH]);
  assertEquals(rastro.apagadosPublico, [PATH_PUBLICO]);
});

Deno.test("recusa do banco no registro apaga a borrada e o original nao registrados", async () => {
  const { deps, rastro } = falsos({
    registrar: () => Promise.reject(new ErroPublicacao("jogo_fora_da_lista")),
  });
  const err = await assertRejects(async () => publicar(await pedido(), ATOR, deps), ErroPublicacao);
  assertEquals(err.codigo, "jogo_fora_da_lista");
  assertEquals(rastro.apagadosPublico, [PATH_PUBLICO]);
  assertEquals(rastro.apagados, [PATH]);
});

Deno.test("foto acima de 8 MP é recusada pelo cabeçalho, antes de decodificar, e apagada", async () => {
  const grande = cabecalhoJpeg(8000, 6000);
  const { deps, rastro } = falsos({ baixar: () => Promise.resolve(grande) });
  const err = await assertRejects(
    async () => publicar(await pedido({ sha256_cliente: await sha256Hex(grande) }), ATOR, deps),
    ErroPublicacao,
  );
  assertEquals(err.codigo, "imagem_grande_demais");
  assertEquals(rastro.apagados, [PATH]);
  assertEquals(rastro.registros.length, 0);
});
