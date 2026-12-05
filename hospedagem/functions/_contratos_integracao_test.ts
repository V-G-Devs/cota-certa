import { ok as assert, strictEqual as assertEquals } from "node:assert";
import { tratarPrevia } from "../../supabase/functions/gerar_previa_convite/previa.ts";
import { comPrevia } from "../../supabase/functions/verificar_cota/previa.ts";
import { criarPagina } from "./_pagina.ts";

const origem = "https://cotacerta.app";
const html =
  '<head><!-- og:inicio --><meta property="og:title" content="antigo"><!-- og:fim --></head><body>app</body>';

Deno.test("integracao b: Edge real publica contagens, nunca dados privados do resumo", async () => {
  const buscar = (req: Request) =>
    tratarPrevia(req, {
      urlFuncao: "https://projeto.supabase.co/functions/v1/gerar_previa_convite",
      urlPublica: origem,
      servicoObterConvite: () =>
        Promise.resolve({
          error: null,
          data: {
            situacao: "ok",
            bolao: {
              nome: "Bolão de teste",
              estado: "aberto",
              cota_ct: 2500,
              total_cotas: 40,
              fecha_em: "2026-12-30T21:00:00Z",
              organizador: { nome_completo: "NOME_PRIVADO", telefone: "TELEFONE_PRIVADO" },
            },
            contagens: { reservadas: 20, pagas: 8 },
          },
        }),
      gerarCapa: () => {
        throw new Error("JSON nao deve gerar PNG");
      },
    });
  const r = await criarPagina("b", buscar)({
    request: new Request(`${origem}/b/TESTE26`),
    params: { codigo: "TESTE26" },
    env: {
      SUPABASE_URL: "https://projeto.supabase.co",
      ASSETS: { fetch: () => Promise.resolve(new Response(html)) },
    },
  });
  const texto = await r.text();
  assertEquals(r.status, 200);
  assert(texto.includes("28 de 40 cotas reservadas"));
  assert(texto.includes("R$ 25,00"));
  assert(!texto.includes("PRIVADO"));
  assertEquals(texto.match(/property="og:title"/g)?.length, 1);
});

Deno.test("integracao v: adaptador real retira nome e telefone da cota", async () => {
  const buscar = comPrevia(
    () =>
      Promise.resolve(Response.json({
        cota: {
          numero: 7,
          total_cotas: 40,
          situacao: "paga_incluida",
          nome: "NOME_PRIVADO",
          telefone: "TELEFONE_PRIVADO",
        },
        bolao: { nome: "BOLAO_PRIVADO" },
        lista: { codigo_publico: "ABCD-1234" },
      })),
    origem,
  );
  const r = await criarPagina("v", buscar)({
    request: new Request(`${origem}/v/fixture`),
    params: { codigo: "fixture" },
    env: {
      SUPABASE_URL: "https://projeto.supabase.co",
      ASSETS: { fetch: () => Promise.resolve(new Response(html)) },
    },
  });
  const texto = await r.text();
  assertEquals(r.status, 200);
  assert(texto.includes("Cota 7 de 40"));
  assert(texto.includes("Cota verificada"));
  assert(!texto.includes("PRIVADO"));
});
