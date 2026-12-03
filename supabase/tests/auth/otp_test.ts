// F03.1 — login por telefone no Auth local: captcha antes do envio, limite por número,
// sessão com refresh token, código errado e e-mail desligado.
// Rodar logo após `supabase db reset` (o limite por número usa a data do último envio gravada).
import { assert, assertEquals, assertNotEquals } from "jsr:@std/assert@1";
import { CAPTCHA, CODIGO, FONE_1, FONE_2, novo } from "./_cliente.ts";

Deno.test("sem captcha o código não é enviado", async () => {
  const { error } = await novo().auth.signInWithOtp({ phone: FONE_1 });
  assertEquals(error?.code, "captcha_failed");
});

Deno.test("com captcha envia; reenvio imediato é barrado pelo limite por número", async () => {
  const c = novo();
  const primeiro = await c.auth.signInWithOtp({
    phone: FONE_1,
    options: { captchaToken: CAPTCHA },
  });
  assertEquals(primeiro.error, null);
  const { error } = await c.auth.signInWithOtp({
    phone: FONE_1,
    options: { captchaToken: CAPTCHA },
  });
  assertEquals(error?.status, 429);
  assertEquals(error?.code, "over_sms_send_rate_limit");
});

Deno.test("código certo abre sessão com refresh token; refresh renova", async () => {
  const c = novo();
  const { data, error } = await c.auth.verifyOtp({ phone: FONE_1, token: CODIGO, type: "sms" });
  assertEquals(error, null);
  assert(data.session?.refresh_token);
  const r = await c.auth.refreshSession();
  assertEquals(r.error, null);
  assertNotEquals(r.data.session?.refresh_token, data.session?.refresh_token);
});

Deno.test("código errado devolve otp_expired", async () => {
  const c = novo();
  await c.auth.signInWithOtp({ phone: FONE_2, options: { captchaToken: CAPTCHA } });
  const { error } = await c.auth.verifyOtp({ phone: FONE_2, token: "000000", type: "sms" });
  assertEquals(error?.code, "otp_expired");
});

Deno.test("login por e-mail desligado", async () => {
  const { error } = await novo().auth.signInWithOtp({
    email: "pessoa@exemplo.test",
    options: { captchaToken: CAPTCHA },
  });
  assert(error);
});
