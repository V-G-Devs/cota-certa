// Edge `simular_jogos` (F04.4): quantos jogos o rascunho compra em cada formato. Lê o rascunho e as
// regras por `public.ler_rascunho` com o JWT do usuário (só o organizador passa). Sem segredos.
import { createClient } from "npm:@supabase/supabase-js@2";
import { tratarSimulacao } from "./http.ts";

const URL = Deno.env.get("SUPABASE_URL")!;
const CHAVE = Deno.env.get("SUPABASE_ANON_KEY")!;

Deno.serve((req) =>
  tratarSimulacao(req, (authorization) => {
    const cliente = createClient(URL, CHAVE, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    return async (bolaoId) => {
      const { data, error } = await cliente.rpc("ler_rascunho", { p_bolao_id: bolaoId });
      return { data, error };
    };
  })
);
