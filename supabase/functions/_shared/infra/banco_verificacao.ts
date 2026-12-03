import { comBanco } from "./banco.ts";
import type { DadosPublicos } from "./verificacao_publica.ts";

export const consultasVerificacao = {
  consumir: (chave: string) =>
    comBanco(async (sql) => {
      const [{ permitido }] = await sql<{ permitido: boolean }[]>`
        select interno.consumir_limite(${chave}, 60, interval '1 minute') as permitido
      `;
      return permitido;
    }),
  porToken: (hashHex: string) =>
    comBanco(async (sql) => {
      const [{ dados }] = await sql<{ dados: DadosPublicos | null }[]>`
        select interno.verificacao_por_token(pg_catalog.decode(${hashHex}, 'hex')) as dados
      `;
      return dados;
    }),
  porSelo: (codigo: string, hashHex: string | null) =>
    comBanco(async (sql) => {
      const [{ dados }] = await sql<{ dados: unknown }[]>`
        select interno.verificacao_por_selo(${codigo}, ${hashHex}) as dados
      `;
      return dados;
    }),
};
