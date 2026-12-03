// Dependências reais da Edge `processar_lista`: leem a entrada e gravam a candidata pelo esquema
// `interno` com uma conexão direta ao Postgres. Separado do `index.ts` para o teste de integração
// usar o mesmo código contra o banco local.
import type { Sql } from "../_shared/infra/banco.ts";
import { type DepsProcessar, type EntradaBanco, ErroServico, listaParaBanco } from "./processar.ts";

function converterErroPg(erro: unknown): never {
  if (erro && typeof erro === "object" && "code" in erro && erro.code === "P0001") {
    const mensagem = "message" in erro && typeof erro.message === "string"
      ? erro.message
      : "erro_banco";
    throw new ErroServico(mensagem);
  }
  throw erro;
}

export function depsBanco(sql: Sql): DepsProcessar {
  return {
    lerEntrada: async (id) => {
      try {
        const rows = await sql<{ entrada: EntradaBanco }[]>`
          select interno.ler_entrada_montagem(${id}::uuid) as entrada
        `;
        return rows[0].entrada;
      } catch (erro) {
        converterErroPg(erro);
      }
    },
    gravar: async (id, base, baseHashHex, lista) => {
      try {
        // sql.json: uma string JSON em ${...}::jsonb seria serializada de novo e chegaria ao banco
        // como string JSON, não objeto (interno.montar_jogos recusaria com campo_invalido).
        const payload = sql.json(listaParaBanco(lista) as Parameters<Sql["json"]>[0]);
        const rows = await sql<{ lista_id: string }[]>`
          select interno.montar_jogos(
            ${id}::uuid,
            ${base}::text,
            decode(${baseHashHex}::text, 'hex'),
            ${payload}
          ) as lista_id
        `;
        return rows[0].lista_id;
      } catch (erro) {
        converterErroPg(erro);
      }
    },
  };
}
