// Edge `obter_convite` (F05.2): convite público /b/CODIGO. verify_jwt desligado (visitante sem conta);
// o JWT, quando vem, é validado no Auth só para preencher `minha_situacao`.
import { createClient } from "npm:@supabase/supabase-js@2";
import { tratarObterConvite } from "./convite.ts";

const servico = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false, autoRefreshToken: false } },
);

Deno.serve((req) =>
  tratarObterConvite(req, {
    usuarioDoToken: async (token) => {
      const { data, error } = await servico.auth.getUser(token);
      return error || !data.user ? null : data.user.id;
    },
    servicoObterConvite: async (codigo, authId, ipHash) => {
      const { data, error } = await servico.rpc("servico_obter_convite", {
        p_codigo: codigo,
        p_auth_id: authId,
        p_ip_hash: ipHash,
      });
      return { data, error };
    },
  })
);
