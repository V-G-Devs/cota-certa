// Edge `gerar_pix_teste` (F04.8): Pix de R$ 0,01 para o organizador conferir a chave (D-13.28).
// Valida o JWT no Auth e lê a chave com a chave de serviço (secret do ambiente, nunca no código);
// `servico_pix_teste` só devolve dados ao organizador do bolão.
import { createClient } from "npm:@supabase/supabase-js@2";
import { tratarPixTeste } from "./handler.ts";

const URL = Deno.env.get("SUPABASE_URL")!;
const servico = createClient(URL, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false, autoRefreshToken: false },
});

Deno.serve((req) =>
  tratarPixTeste(req, {
    usuarioDoToken: async (token) => {
      const { data, error } = await servico.auth.getUser(token);
      return error || !data.user ? null : data.user.id;
    },
    servicoPixTeste: async (bolaoId, authId) => {
      const { data, error } = await servico.rpc("servico_pix_teste", {
        p_bolao_id: bolaoId,
        p_auth_id: authId,
      });
      return { data, error };
    },
  })
);
