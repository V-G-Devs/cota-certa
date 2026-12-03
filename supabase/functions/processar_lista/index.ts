// Edge de serviço `processar_lista` (F08.5): lê a entrada congelada em `interno.ler_entrada_montagem`,
// roda `montarJogos` do domínio F01 e grava a candidata em `interno.montar_jogos`.
// Nunca calcula selo; nunca registra semente ou token em log.
import { comBanco } from "../_shared/infra/banco.ts";
import {
  criarHandler,
  type EntradaBanco,
  ErroServico,
  listaParaBanco,
  processar,
} from "./processar.ts";

function converterErroPg(erro: unknown): never {
  if (erro && typeof erro === "object" && "code" in erro && erro.code === "P0001") {
    const mensagem = "message" in erro && typeof erro.message === "string"
      ? erro.message
      : "erro_banco";
    throw new ErroServico(mensagem);
  }
  throw erro;
}

const tokenServico = Deno.env.get("TOKEN_SERVICO") ?? "";

Deno.serve(
  criarHandler({
    tokenServico,
    processarPedido: (pedido) =>
      comBanco((sql) =>
        processar(pedido, {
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
              const payload = JSON.stringify(listaParaBanco(lista));
              const rows = await sql<{ lista_id: string }[]>`
                select interno.montar_jogos(
                  ${id}::uuid,
                  ${base}::text,
                  decode(${baseHashHex}::text, 'hex'),
                  ${payload}::jsonb
                ) as lista_id
              `;
              return rows[0].lista_id;
            } catch (erro) {
              converterErroPg(erro);
            }
          },
        })
      ),
  }),
);
