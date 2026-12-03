import { createClient } from "npm:@supabase/supabase-js@2";
import { type FolhaRegistro, tratarGerarFolhaPdf } from "./folha.ts";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const chavePublica = Deno.env.get("SUPABASE_ANON_KEY")!;
const urlPublica = Deno.env.get("URL_PUBLICA") ?? "https://cotacerta.app";

Deno.serve((req) =>
  tratarGerarFolhaPdf(req, {
    urlPublica,
    lerFolha: async (bolaoId, authorization) => {
      const cliente = createClient(supabaseUrl, chavePublica, {
        global: { headers: { Authorization: authorization } },
        auth: { persistSession: false, autoRefreshToken: false },
      });
      const { data, error } = await cliente.rpc("ler_folha_registro", { p_bolao_id: bolaoId });
      return { data: data as FolhaRegistro | null, error };
    },
  })
);
