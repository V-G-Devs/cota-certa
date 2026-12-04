import { assertEquals } from "jsr:@std/assert@1";

const url = Deno.env.get("SUPABASE_URL_LOCAL") ?? "http://127.0.0.1:54321";
const apikey = Deno.env.get("SUPABASE_ANON_KEY");

Deno.test({
  name: "F13: Edges públicas respondem sem sessão pelo gateway local",
  ignore: !apikey,
  fn: async () => {
    const headers = { apikey: apikey! };
    for (
      const [funcao, codigo] of [
        ["verificar_cota", "42".repeat(32)],
        ["verificar_lista", "FFFF-FFFF"],
      ]
    ) {
      const resposta = await fetch(`${url}/functions/v1/${funcao}?codigo=${codigo}`, { headers });
      const dados = await resposta.json();
      assertEquals(resposta.status, 404, JSON.stringify(dados));
      assertEquals(dados, { codigo: "codigo_nao_encontrado" });
      assertEquals(resposta.headers.get("cache-control"), "no-store");
    }
  },
});
