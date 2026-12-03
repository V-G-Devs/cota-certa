// Edge de serviço `processar_lista` (F08.5): lê a entrada congelada em `interno.ler_entrada_montagem`,
// roda `montarJogos` do domínio F01 e grava a candidata em `interno.montar_jogos`.
// Nunca calcula selo; nunca registra semente ou token em log.
import { comBanco } from "../_shared/infra/banco.ts";
import { depsBanco } from "./banco.ts";
import { criarHandler, processar } from "./processar.ts";

const tokenServico = Deno.env.get("TOKEN_SERVICO") ?? "";

Deno.serve(
  criarHandler({
    tokenServico,
    processarPedido: (pedido) => comBanco((sql) => processar(pedido, depsBanco(sql))),
  }),
);
