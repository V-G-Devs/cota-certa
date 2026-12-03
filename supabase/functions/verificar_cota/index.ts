import { consultasVerificacao } from "../_shared/infra/banco_verificacao.ts";
import { criarVerificacao } from "../_shared/infra/verificacao_publica.ts";

if (import.meta.main) {
  Deno.serve(criarVerificacao("cota", {
    ...consultasVerificacao,
    chaveBorda: Deno.env.get("CHAVE_BORDA_PREVIA"),
  }));
}
