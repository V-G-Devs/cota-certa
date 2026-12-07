// Edge `conectar_abacatepay` (F16.4): só monta as dependências reais; a lógica está em handler.ts.
import { createClient } from "npm:@supabase/supabase-js@2";
import { criarClienteAbacatePay } from "../_shared/infra/abacatepay.ts";
import { comBanco } from "../_shared/infra/banco.ts";
import { gerarSegredoWebhook, portaConexaoSql } from "../_shared/infra/conexao_abacatepay.ts";
import { criarHandler } from "./handler.ts";

const servico = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false, autoRefreshToken: false } },
);

Deno.serve((req) =>
  comBanco((sql) =>
    criarHandler({
      porta: portaConexaoSql(sql),
      clienteAbacatePay: (chave) => criarClienteAbacatePay(chave),
      urlWebhook: Deno.env.get("URL_WEBHOOK_COTA")!,
      gerarSegredo: gerarSegredoWebhook,
      permiteDev: Deno.env.get("ABACATEPAY_PERMITE_DEV") === "1",
      verificarJwt: async (jwt) => {
        const { data, error } = await servico.auth.getUser(jwt);
        return error || !data.user ? null : data.user.id;
      },
    })(req)
  )
);
