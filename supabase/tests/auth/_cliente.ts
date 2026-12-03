// Apoio dos testes do Auth local. URL e chave pública vêm de `supabase status -o env`
// (SUPABASE_URL ou API_URL; SUPABASE_ANON_KEY ou PUBLISHABLE_KEY). Nada de segredo aqui.
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";

export const URL = Deno.env.get("SUPABASE_URL") ?? Deno.env.get("API_URL") ??
  "http://127.0.0.1:54321";
const CHAVE = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("PUBLISHABLE_KEY");

/** Token de teste aceito pelo segredo de teste público do Turnstile (sempre aprova). */
export const CAPTCHA = "XXXX.DUMMY.TOKEN.XXXX";

/** Números de teste do `auth.sms.test_otp` (config.jsonc), todos com o código 123456. */
export const FONE_1 = "+5569900000001";
export const FONE_2 = "+5569900000002";
export const FONE_3 = "+5569900000003";
/** F04 (criar/publicar): números só desse teste, para não cair no limite de reenvio dos outros. */
export const FONE_4 = "+5569900000004";
export const FONE_5 = "+5569900000005";
/** F05 (convite e reserva): números só desse teste. */
export const FONE_6 = "+5569900000006";
export const FONE_7 = "+5569900000007";
/** F06 (pagamentos): números só desse teste. */
export const FONE_8 = "+5569900000008";
export const FONE_9 = "+5569900000009";
export const CODIGO = "123456";

export function novo(): SupabaseClient {
  if (!CHAVE) throw new Error("defina SUPABASE_ANON_KEY (chave publicável do supabase status)");
  return createClient(URL, CHAVE, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  });
}
