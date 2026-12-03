// F03.1 — limite de verificações por IP (token_verifications = 30 por 5 min).
// O GoTrue só aplica os limites por IP quando GOTRUE_RATE_LIMIT_HEADER está definido (o projeto
// hospedado define; o Supabase CLI 3.5 não expõe a opção). Por isso este teste só roda com
// TESTAR_LIMITE_IP=1, contra o ensaio (F17) ou um Auth com o cabeçalho configurado.
// O limitador fica em memória: rodar logo após reiniciar o Auth.
import { assertEquals } from "jsr:@std/assert@1";
import { FONE_3, novo } from "./_cliente.ts";

Deno.test({
  name: "31ª verificação do mesmo IP em 5 min é barrada",
  ignore: Deno.env.get("TESTAR_LIMITE_IP") !== "1",
  fn: async () => {
    let ultimo;
    for (let i = 0; i < 31; i++) {
      ultimo = await novo().auth.verifyOtp({ phone: FONE_3, token: "000000", type: "sms" });
    }
    assertEquals(ultimo?.error?.code, "over_request_rate_limit");
  },
});
