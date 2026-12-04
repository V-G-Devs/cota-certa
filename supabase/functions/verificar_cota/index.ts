import { consultasVerificacao } from "../_shared/infra/banco_verificacao.ts";
import { criarVerificacao } from "../_shared/infra/verificacao_publica.ts";
import { comPrevia } from "./previa.ts";

if (import.meta.main) {
  const verificar = criarVerificacao("cota", {
    ...consultasVerificacao,
    chaveBorda: Deno.env.get("CHAVE_BORDA_PREVIA"),
  });
  Deno.serve(comPrevia(verificar, Deno.env.get("URL_PUBLICA") ?? "https://cotacerta.app"));
}
