// Edge `gerar_previa_convite` (F05.3): dados Open Graph e capa do convite. verify_jwt desligado
// (o WhatsApp e a Pages Function chamam sem conta). URL_PUBLICA e URL_FUNCAO_PREVIA não são segredos.
import { createClient } from "npm:@supabase/supabase-js@2";
import { tratarPrevia } from "./previa.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const servico = createClient(SUPABASE_URL, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false, autoRefreshToken: false },
});

Deno.serve((req) =>
  tratarPrevia(req, {
    urlFuncao: Deno.env.get("URL_FUNCAO_PREVIA") ??
      `${SUPABASE_URL}/functions/v1/gerar_previa_convite`,
    urlPublica: Deno.env.get("URL_PUBLICA") ?? "https://cotacerta.app",
    chaveBorda: Deno.env.get("CHAVE_BORDA_PREVIA") ?? undefined,
    servicoObterConvite: async (codigo, authId, ipHash) => {
      const { data, error } = await servico.rpc("servico_obter_convite", {
        p_codigo: codigo,
        p_auth_id: authId,
        p_ip_hash: ipHash,
      });
      return { data, error };
    },
    // carregado só quando pedem a capa: o JSON não depende do wasm do og_edge
    gerarCapa: async (resumo) => (await import("./capa.tsx")).gerarCapa(resumo),
  })
);
