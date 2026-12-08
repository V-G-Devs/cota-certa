import { assertEquals } from "jsr:@std/assert@1";
import { criarHandler, type DepsPainel, ErroPainel } from "./acoes.ts";

const ocorrenciaId = "00000000-0000-4000-a000-000000000001";
const operadorId = "00000000-0000-4000-a000-000000000002";

function deps(alteracoes: Partial<DepsPainel> = {}): DepsPainel {
  return {
    resolverUsuario: () => Promise.resolve({ perfilId: operadorId, aal: "aal2" }),
    temPapelTriagem: () => Promise.resolve(true),
    listar: () => Promise.resolve([]),
    ler: () => Promise.resolve({}),
    triar: () => Promise.resolve(2),
    ...alteracoes,
  };
}

function pedido(corpo: Record<string, unknown>): Request {
  return new Request("http://localhost", {
    method: "POST",
    headers: { authorization: "Bearer jwt-de-teste" },
    body: JSON.stringify(corpo),
  });
}

const triagem = {
  acao: "triar",
  ocorrencia_id: ocorrenciaId,
  versao: 1,
  estado: "em_triagem",
  prioridade: "alta",
  motivo: "iniciar triagem",
};

Deno.test("JWT aal1 responde 403 mfa_exigido", async () => {
  const handler = criarHandler(deps({
    resolverUsuario: () => Promise.resolve({ perfilId: operadorId, aal: "aal1" }),
  }));
  const resposta = await handler(pedido({ acao: "listar" }));
  assertEquals(resposta.status, 403);
  assertEquals(await resposta.json(), { codigo: "mfa_exigido" });
});

Deno.test("JWT sem papel triagem responde 403 sem_permissao", async () => {
  const handler = criarHandler(deps({ temPapelTriagem: () => Promise.resolve(false) }));
  const resposta = await handler(pedido({ acao: "listar" }));
  assertEquals(resposta.status, 403);
  assertEquals(await resposta.json(), { codigo: "sem_permissao" });
});

Deno.test("triagem usa somente o operador verificado", async () => {
  const handler = criarHandler(deps({
    triar: (entrada) => {
      assertEquals(entrada.operadorId, operadorId);
      assertEquals(entrada.ocorrenciaId, ocorrenciaId);
      return Promise.resolve(2);
    },
  }));
  const resposta = await handler(pedido({ ...triagem, operador_id: ocorrenciaId }));
  assertEquals(resposta.status, 200);
  assertEquals(await resposta.json(), { versao: 2 });
});

Deno.test("versao_desatualizada retorna 409", async () => {
  const handler = criarHandler(deps({
    triar: () => Promise.reject(new ErroPainel("versao_desatualizada")),
  }));
  const resposta = await handler(pedido(triagem));
  assertEquals(resposta.status, 409);
  assertEquals(await resposta.json(), { codigo: "versao_desatualizada" });
});

Deno.test("listar responde no contrato que o app lê (PGX-412)", async () => {
  const contrato = JSON.parse(
    await Deno.readTextFile(
      new URL("../../tests/contratos/painel_ocorrencias_listar.json", import.meta.url),
    ),
  );
  const handler = criarHandler(deps({ listar: () => Promise.resolve(contrato.itens) }));
  const resposta = await handler(pedido({ acao: "listar" }));
  assertEquals(resposta.status, 200);
  assertEquals(await resposta.json(), contrato);
});
