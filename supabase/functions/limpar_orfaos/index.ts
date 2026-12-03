// Edge de serviço `limpar_orfaos` (F10, revisão): chamada de hora em hora pelo pg_cron
// (`interno.disparar_limpeza_orfaos`) com TOKEN_SERVICO. Apaga pela API do Storage, que remove o
// arquivo e a linha de `storage.objects`; apagar só a linha no banco deixaria o arquivo para trás.
import { createClient } from "npm:@supabase/supabase-js@2";
import { comBanco } from "../_shared/infra/banco.ts";
import { criarHandler, type Orfao } from "./limpar.ts";

const servico = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false, autoRefreshToken: false } },
);

// Prazo bem acima da validade da URL de envio (2 h): nada em curso é apagado.
const IDADE_MINIMA = "24 hours";
const LOTE = 500;

Deno.serve(
  criarHandler({
    tokenServico: Deno.env.get("TOKEN_SERVICO") ?? "",
    listar: () =>
      comBanco((sql) =>
        sql<Orfao[]>`
          select bucket, caminho
            from interno.uploads_orfaos(${IDADE_MINIMA}::interval, ${LOTE}::int)
        `
      ),
    remover: async (bucket, caminhos) => {
      const { error } = await servico.storage.from(bucket).remove(caminhos);
      if (error) throw error;
    },
  }),
);
