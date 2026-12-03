import { assertEquals } from "jsr:@std/assert@1";
import { CABECALHO_CHAVE_BORDA, CABECALHO_IP_VISITANTE, ipDoCliente } from "./ip_cliente.ts";

const req = (headers: Record<string, string>) => new Request("http://x/", { headers });

Deno.test("Supabase hospedado: cf-connecting-ip vence o x-forwarded-for", () => {
  assertEquals(
    ipDoCliente(req({ "cf-connecting-ip": "198.51.100.4", "x-forwarded-for": "203.0.113.7" })),
    "198.51.100.4",
  );
});

Deno.test("x-forwarded-for forjado pelo cliente não muda o IP (com cf-connecting-ip)", () => {
  const base = { "cf-connecting-ip": "198.51.100.4" };
  const a = ipDoCliente(req({ ...base, "x-forwarded-for": "1.1.1.1, 198.51.100.4" }));
  const b = ipDoCliente(req({ ...base, "x-forwarded-for": "9.9.9.9, 198.51.100.4" }));
  const c = ipDoCliente(req(base));
  assertEquals([a, b, c], ["198.51.100.4", "198.51.100.4", "198.51.100.4"]);
});

Deno.test("sem cf-connecting-ip (stack local): último item, o que o gateway acrescenta", () => {
  const a = ipDoCliente(req({ "x-forwarded-for": "1.1.1.1, 172.18.0.1" }));
  const b = ipDoCliente(req({ "x-forwarded-for": "9.9.9.9, 8.8.8.8 , 172.18.0.1" }));
  assertEquals([a, b], ["172.18.0.1", "172.18.0.1"]);
});

Deno.test("sem cabeçalho nenhum: vazio", () => {
  assertEquals(ipDoCliente(req({})), "");
});

Deno.test("IP do visitante repassado pela borda só vale com a chave da borda", () => {
  const h = {
    "cf-connecting-ip": "2a06:98c0:3600::103",
    [CABECALHO_IP_VISITANTE]: "203.0.113.50",
  };
  const chave = "chave-da-borda-de-teste";
  assertEquals(
    ipDoCliente(req({ ...h, [CABECALHO_CHAVE_BORDA]: chave }), { chaveBorda: chave }),
    "203.0.113.50",
  );
  assertEquals(
    ipDoCliente(req({ ...h, [CABECALHO_CHAVE_BORDA]: "errada" }), { chaveBorda: chave }),
    "2a06:98c0:3600::103",
    "chave errada: ignora o cabeçalho",
  );
  assertEquals(
    ipDoCliente(req({ ...h, [CABECALHO_CHAVE_BORDA]: chave })),
    "2a06:98c0:3600::103",
    "Edge sem chave configurada: ignora o cabeçalho",
  );
  assertEquals(
    ipDoCliente(req({ ...h, [CABECALHO_CHAVE_BORDA]: "" }), { chaveBorda: "" }),
    "2a06:98c0:3600::103",
    "chave vazia nunca vale",
  );
});
