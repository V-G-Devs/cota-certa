import { assertEquals } from "jsr:@std/assert@1";
import { autorizar, criarHandler, type DepsPainel, ErroPainel, type VersaoBanco } from "./acoes.ts";

function criarDepsBase(overrides: Partial<DepsPainel> = {}): DepsPainel {
  return {
    resolverUsuario: (jwt) => {
      if (jwt === "jwt-ana") {
        return Promise.resolve({ authId: "auth-ana", perfilId: "perfil-ana", aal: "aal2" });
      }
      if (jwt === "jwt-bia") {
        return Promise.resolve({ authId: "auth-bia", perfilId: "perfil-bia", aal: "aal2" });
      }
      if (jwt === "jwt-ana-aal1") {
        return Promise.resolve({ authId: "auth-ana", perfilId: "perfil-ana", aal: "aal1" });
      }
      if (jwt === "jwt-comum") {
        return Promise.resolve({ authId: "auth-comum", perfilId: "perfil-comum", aal: "aal2" });
      }
      return Promise.resolve(null);
    },
    temPapelResultado: (perfilId) =>
      Promise.resolve(perfilId === "perfil-ana" || perfilId === "perfil-bia"),
    listarVersoes: () => Promise.resolve([]),
    proporResultado: () =>
      Promise.resolve({
        id: "r1",
        concurso_id: "c1",
        versao: 1,
        estado: "provisorio",
        origem: "manual",
        dezenas: [4, 10, 17, 29, 44, 55],
        faixas: {},
        criado_em: "2026-12-31T23:05:00Z",
        confirmado_em: null,
        motivo_divergencia: null,
      }),
    confirmarResultado: () =>
      Promise.resolve({
        id: "r1",
        concurso_id: "c1",
        versao: 1,
        estado: "oficial",
        origem: "manual",
        dezenas: [4, 10, 17, 29, 44, 55],
        faixas: {},
        criado_em: "2026-12-31T23:05:00Z",
        confirmado_em: "2026-12-31T23:06:00Z",
        motivo_divergencia: null,
      }),
    dispararProcessamento: () => Promise.resolve(),
    ...overrides,
  };
}

Deno.test("JWT sem papel resultado recebe 403 sem_permissao", async () => {
  const deps = criarDepsBase();
  const handler = criarHandler(deps);

  const resp = await handler(
    new Request("http://localhost/painel_resultado", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: "Bearer jwt-comum",
      },
      body: JSON.stringify({ acao: "listar", concurso_id: "c1" }),
    }),
  );

  assertEquals(resp.status, 403);
  assertEquals(await resp.json(), { codigo: "sem_permissao" });
});

Deno.test("JWT aal1 de operador com papel resultado recebe 403 mfa_exigido", async () => {
  let chamou = false;
  const handler = criarHandler(criarDepsBase({
    listarVersoes: () => {
      chamou = true;
      return Promise.resolve([]);
    },
  }));

  const resp = await handler(
    new Request("http://localhost/painel_resultado", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: "Bearer jwt-ana-aal1" },
      body: JSON.stringify({ acao: "listar", concurso_id: "c1" }),
    }),
  );

  assertEquals(resp.status, 403);
  assertEquals(await resp.json(), { codigo: "mfa_exigido" });
  assertEquals(chamou, false);
});

Deno.test("autorizar resolve operadorId do JWT para papel resultado", async () => {
  const deps = criarDepsBase();
  assertEquals(await autorizar(deps, "jwt-ana"), { operadorId: "perfil-ana" });
});

Deno.test("listar oculta dezenas de versao nao confirmada pelo operador e mostra a que ele propos", async () => {
  const versoesBanco: VersaoBanco[] = [
    {
      id: "r1",
      versao: 1,
      estado: "provisorio",
      origem: "manual",
      dezenas: [4, 10, 17, 29, 44, 55],
      faixas: { sena: { ganhadores: 1, valor_ct: 100000, base: "bruto" } },
      criado_em: "2026-12-31T23:05:00Z",
      confirmado_em: null,
      motivo_divergencia: null,
      confirmacoes: 1,
      confirmado_pelo_operador: true,
    },
    {
      id: "r2",
      versao: 2,
      estado: "provisorio",
      origem: "manual",
      dezenas: [1, 2, 3, 4, 5, 6],
      faixas: {},
      criado_em: "2026-12-31T23:06:00Z",
      confirmado_em: null,
      motivo_divergencia: null,
      confirmacoes: 1,
      confirmado_pelo_operador: false,
    },
  ];

  const handler = criarHandler(
    criarDepsBase({
      listarVersoes: () => Promise.resolve(versoesBanco),
    }),
  );

  const resp = await handler(
    new Request("http://localhost/painel_resultado", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: "Bearer jwt-ana",
      },
      body: JSON.stringify({ acao: "listar", concurso_id: "c1" }),
    }),
  );

  assertEquals(resp.status, 200);
  const corpo = await resp.json();
  assertEquals(corpo.versoes.length, 2);
  assertEquals(corpo.versoes[0].dezenas, [4, 10, 17, 29, 44, 55]);
  assertEquals("dezenas" in corpo.versoes[1], false);
});

Deno.test("confirmar usa operador do JWT ignorando operador_id forjado e dispara processamento se oficial", async () => {
  let operadorRecebido = "";
  let processou = false;

  const handler = criarHandler(
    criarDepsBase({
      confirmarResultado: (args) => {
        operadorRecebido = args.operadorId;
        return Promise.resolve({
          id: args.resultadoId,
          concurso_id: "c1",
          versao: 1,
          estado: "oficial",
          origem: "manual",
          dezenas: args.dezenas,
          faixas: args.faixas,
          criado_em: "2026-12-31T23:05:00Z",
          confirmado_em: "2026-12-31T23:06:00Z",
          motivo_divergencia: null,
        });
      },
      dispararProcessamento: () => {
        processou = true;
        return Promise.resolve();
      },
    }),
  );

  const resp = await handler(
    new Request("http://localhost/painel_resultado", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: "Bearer jwt-bia",
      },
      body: JSON.stringify({
        acao: "confirmar",
        resultado_id: "r1",
        operador_id: "perfil-ana",
        dezenas: [4, 10, 17, 29, 44, 55],
        faixas: {},
      }),
    }),
  );

  assertEquals(resp.status, 200);
  assertEquals(operadorRecebido, "perfil-bia");
  assertEquals(processou, true);
});

Deno.test("erro conteudo_diferente da RPC vira 409 com o codigo", async () => {
  const handler = criarHandler(
    criarDepsBase({
      confirmarResultado: () => Promise.reject(new ErroPainel("conteudo_diferente", 409)),
    }),
  );

  const resp = await handler(
    new Request("http://localhost/painel_resultado", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: "Bearer jwt-bia",
      },
      body: JSON.stringify({
        acao: "confirmar",
        resultado_id: "r1",
        dezenas: [4, 10, 17, 29, 44, 56],
        faixas: {},
      }),
    }),
  );

  assertEquals(resp.status, 409);
  assertEquals(await resp.json(), { codigo: "conteudo_diferente" });
});

Deno.test("confirmar repassa a chave de acao do corpo (reenvio depois de falha de rede)", async () => {
  const chaves: (string | null)[] = [];
  const handler = criarHandler(
    criarDepsBase({
      confirmarResultado: (args) => {
        chaves.push(args.chave);
        return Promise.reject(new ErroPainel("conteudo_diferente", 409));
      },
    }),
  );
  const pedir = (corpo: Record<string, unknown>) =>
    handler(
      new Request("http://localhost/painel_resultado", {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: "Bearer jwt-bia" },
        body: JSON.stringify({
          acao: "confirmar",
          resultado_id: "r1",
          dezenas: [4, 10, 17, 29, 44, 55],
          faixas: {},
          ...corpo,
        }),
      }),
    );

  await pedir({ chave: "6f1d2c3b-aaaa-4bbb-8ccc-000000000001" });
  await pedir({});
  assertEquals(chaves, ["6f1d2c3b-aaaa-4bbb-8ccc-000000000001", null]);

  for (const chave of ["curta", 42, "x".repeat(201)]) {
    const resp = await pedir({ chave });
    assertEquals(resp.status, 400);
    assertEquals(await resp.json(), { codigo: "campo_invalido" });
  }
  assertEquals(chaves.length, 2);
});
