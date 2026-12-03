import { assertEquals } from "jsr:@std/assert@1";
import { crc16Ccitt } from "../_shared/dominio/pix_brcode.ts";
import { type Dependencias, montarPixTeste, tratarPixTeste } from "./handler.ts";

Deno.test("Pix de teste: 1 centavo, txid TESTE + código, CRC válido", () => {
  const c = montarPixTeste({
    chave: "+5511987654321",
    nomeRecebedor: "Carlos A. Silva",
    codigo: "FIRMA7KQ2",
  });
  assertEquals(
    c,
    "00020126360014br.gov.bcb.pix0114+551198765432152040000530398654040.015802BR5914CARLOS A SILVA6006BRASIL62180514TESTEFIRMA7KQ26304F14E",
  );
  assertEquals(c.slice(-4), crc16Ccitt(c.slice(0, -4)));
});

const dados = {
  versao: 1,
  tipo: "cpf",
  chave: "52998224725",
  nome_recebedor: "Carlos A. Silva",
  mascara: "***.982.247-**",
  codigo: "FIRMA7KQ2",
};

function deps(sobre: Partial<Dependencias> = {}): Dependencias {
  return {
    usuarioDoToken: (t) => Promise.resolve(t === "token-bom" ? "auth-1" : null),
    servicoPixTeste: () => Promise.resolve({ data: dados, error: null }),
    ...sobre,
  };
}

function req(corpo: unknown, token: string | null = "token-bom", metodo = "POST"): Request {
  return new Request("http://local/gerar_pix_teste", {
    method: metodo,
    headers: {
      "content-type": "application/json",
      ...(token ? { authorization: `Bearer ${token}` } : {}),
    },
    body: metodo === "POST" ? JSON.stringify(corpo) : undefined,
  });
}

Deno.test("organizador recebe o copia e cola, o nome e a máscara, sem a chave solta", async () => {
  const r = await tratarPixTeste(req({ bolao_id: "b1" }), deps());
  assertEquals(r.status, 200);
  const j = await r.json();
  assertEquals(j.valor_ct, 1);
  assertEquals(j.nome_recebedor, "Carlos A. Silva");
  assertEquals(j.mascara, "***.982.247-**");
  assertEquals(j.copia_e_cola.startsWith("00020126330014br.gov.bcb.pix011152998224725"), true);
  assertEquals(Object.keys(j).sort(), ["copia_e_cola", "mascara", "nome_recebedor", "valor_ct"]);
});

Deno.test("passa ao serviço o usuário do JWT, não o do corpo", async () => {
  let visto = "";
  await tratarPixTeste(
    req({ bolao_id: "b1", auth_id: "outro" }),
    deps({
      servicoPixTeste: (_b, a) => {
        visto = a;
        return Promise.resolve({ data: dados, error: null });
      },
    }),
  );
  assertEquals(visto, "auth-1");
});

Deno.test("JWT ausente ou inválido: 401", async () => {
  assertEquals((await tratarPixTeste(req({ bolao_id: "b1" }, null), deps())).status, 401);
  assertEquals((await tratarPixTeste(req({ bolao_id: "b1" }, "token-ruim"), deps())).status, 401);
});

Deno.test("não organizador: 403; sem chave: 409", async () => {
  const recusa = (codigo: string) =>
    deps({
      servicoPixTeste: () =>
        Promise.resolve({ data: null, error: { code: "P0001", message: codigo } }),
    });
  const r1 = await tratarPixTeste(req({ bolao_id: "b1" }), recusa("sem_permissao"));
  assertEquals([r1.status, (await r1.json()).erro], [403, "sem_permissao"]);
  const r2 = await tratarPixTeste(req({ bolao_id: "b1" }), recusa("chave_pix_ausente"));
  assertEquals([r2.status, (await r2.json()).erro], [409, "chave_pix_ausente"]);
});

Deno.test("corpo sem bolao_id: 400; OPTIONS: preflight", async () => {
  assertEquals((await tratarPixTeste(req({}), deps())).status, 400);
  const o = await tratarPixTeste(req(null, null, "OPTIONS"), deps());
  assertEquals(o.status, 200);
  assertEquals(o.headers.get("access-control-allow-origin"), "*");
});
