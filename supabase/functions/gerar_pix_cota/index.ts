// Edge `gerar_pix_cota` (F06.2): prepara o pagamento da reserva e gera o BR Code Pix.
// Valida o JWT do usuário e chama `servico_preparar_pagamento` com a chave de serviço (D-11).
import { createClient } from "npm:@supabase/supabase-js@2";
import { criarHandler } from "./handler.ts";

const servico = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false, autoRefreshToken: false } },
);

Deno.serve(
  criarHandler({
    verificarJwt: async (jwt) => {
      const { data, error } = await servico.auth.getUser(jwt);
      return error || !data.user ? null : data.user.id;
    },
    chamarRpc: async (nome, params) => {
      const { data, error } = await servico.rpc(nome, params);
      if (error) {
        throw { code: error.code, message: error.message };
      }
      return data;
    },
  }),
);
