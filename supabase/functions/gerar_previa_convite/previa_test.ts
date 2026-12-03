import { assert, assertEquals, assertStringIncludes } from "jsr:@std/assert@1";
import {
  escaparHtml,
  formatarReais,
  injetarMetatags,
  metatagsHtml,
  montarPrevia,
  tratarPrevia,
  versaoCapa,
} from "./previa.ts";
import { hashIp } from "../obter_convite/convite.ts";

const resumo = {
  situacao: "ok",
  bolao: {
    nome: "Bolão da Firma 2026",
    estado: "aberto",
    cota_ct: 2500,
    total_cotas: 40,
    fecha_em: "2026-12-30T21:00:00Z",
  },
  contagens: { reservadas: 28 },
};
const URL_F = "https://x.supabase.co/functions/v1/gerar_previa_convite";

Deno.test("versão da capa muda a cada 5 reservas", () =>
  assertEquals([versaoCapa(24), versaoCapa(25), versaoCapa(28)], [4, 5, 5]));
Deno.test("R$ com vírgula", () => {
  assertEquals(formatarReais(2500), "R$ 25,00");
  assertEquals(formatarReais(123456), "R$ 1.234,56");
});
Deno.test("dados da prévia com contagem, prazo e capa versionada", () => {
  const p = montarPrevia({ codigo: "FIRMA7KQ2", resumo: resumo as never, urlFuncao: URL_F });
  assertEquals(p.titulo, "Bolão da Firma 2026");
  assertStringIncludes(p.descricao, "Cota de R$ 25,00");
  assertStringIncludes(p.descricao, "28 de 40 cotas reservadas");
  assertStringIncludes(p.descricao, "fecha em 30/12 às 18:00");
  assertStringIncludes(p.descricao, "O pagamento é direto com o organizador.");
  assertStringIncludes(p.imagem_url, "codigo=FIRMA7KQ2&capa=1&v=5");
});
Deno.test("reservadas somam as pagas", () => {
  const r = { ...resumo, contagens: { reservadas: 6, pagas: 22 } };
  assertStringIncludes(
    montarPrevia({ codigo: "X1234", resumo: r as never, urlFuncao: URL_F }).descricao,
    "28 de 40",
  );
});
Deno.test("fora de aberto a descrição diz o estado", () => {
  const c = {
    situacao: "ok",
    bolao: { nome: "B", estado: "cancelado", fecha_em: resumo.bolao.fecha_em },
  };
  const f = {
    situacao: "ok",
    bolao: { nome: "B", estado: "fechado", fecha_em: resumo.bolao.fecha_em },
  };
  assertStringIncludes(
    montarPrevia({ codigo: "X1234", resumo: c as never, urlFuncao: URL_F }).descricao,
    "Bolão cancelado",
  );
  assertStringIncludes(
    montarPrevia({ codigo: "X1234", resumo: f as never, urlFuncao: URL_F }).descricao,
    "Bolão fechado",
  );
});

Deno.test("escapa HTML (nome do bolão é texto livre do organizador)", () => {
  assertEquals(
    escaparHtml(`<b>"A" & 'B'</b>`),
    "&lt;b&gt;&quot;A&quot; &amp; &#39;B&#39;&lt;/b&gt;",
  );
  const p = { titulo: `Bolão "><script>alert(1)</script>`, descricao: "d & e", imagem_url: URL_F };
  const html = metatagsHtml(p, "https://cotacerta.app/b/X1234");
  assert(!html.includes("<script>"), "sem script cru");
  assertStringIncludes(html, `property="og:title" content="Bolão &quot;&gt;&lt;script&gt;`);
  assertStringIncludes(html, `content="d &amp; e"`);
  assertStringIncludes(html, `property="og:image:width" content="1200"`);
});

Deno.test("injeta no lugar das metatags padrão e troca o title", () => {
  const index =
    `<head><title>Cota Certa</title><!-- og:inicio --><meta property="og:title" content="Cota Certa"><!-- og:fim --></head>`;
  const p = { titulo: "Bolão X", descricao: "d", imagem_url: URL_F };
  const out = injetarMetatags(index, p, "https://cotacerta.app/b/X1234");
  assertEquals(out.match(/og:title/g)?.length, 1);
  assertStringIncludes(out, `content="Bolão X"`);
  assertStringIncludes(out, "<title>Bolão X · Cota Certa</title>");
});

// --- handler da Edge (sem I/O)

function deps(situacao = "ok", falhaCapa = false) {
  const chamadas: string[] = [];
  return {
    chamadas,
    d: {
      urlFuncao: URL_F,
      urlPublica: "https://cotacerta.app",
      servicoObterConvite: (codigo: string, _a: null, ip: string) => {
        chamadas.push(`${codigo}|${ip.length}`);
        return Promise.resolve({ data: { ...resumo, situacao }, error: null });
      },
      gerarCapa: () =>
        falhaCapa ? Promise.reject(new Error("wasm")) : Promise.resolve(
          new Response(new Uint8Array([137, 80, 78, 71]), {
            headers: { "content-type": "image/png" },
          }),
        ),
    },
  };
}
const req = (qs: string) => new Request(`http://local/gerar_previa_convite${qs}`);

Deno.test("JSON com cache público de 5 min", async () => {
  const { d, chamadas } = deps();
  const r = await tratarPrevia(req("?codigo=firma7kq2"), d);
  assertEquals(r.status, 200);
  assertEquals(r.headers.get("cache-control"), "public, max-age=300");
  assertEquals((await r.json()).titulo, "Bolão da Firma 2026");
  assertEquals(chamadas, ["FIRMA7KQ2|64"]);
});
Deno.test("inexistente ou revogado: 404; limite: 429", async () => {
  assertEquals((await tratarPrevia(req("?codigo=AAAA1"), deps("inexistente").d)).status, 404);
  assertEquals((await tratarPrevia(req("?codigo=AAAA1"), deps("revogado").d)).status, 404);
  assertEquals((await tratarPrevia(req("?codigo=AAAA1"), deps("limite").d)).status, 429);
});
Deno.test("capa=1: PNG; falha na imagem → 302 para a capa padrão", async () => {
  const ok = await tratarPrevia(req("?codigo=FIRMA7KQ2&capa=1&v=5"), deps().d);
  assertEquals(ok.headers.get("content-type"), "image/png");
  assertEquals(ok.headers.get("cache-control"), "public, max-age=300");
  const falha = await tratarPrevia(req("?codigo=FIRMA7KQ2&capa=1"), deps("ok", true).d);
  assertEquals(falha.status, 302);
  assertEquals(falha.headers.get("location"), "https://cotacerta.app/og/convite-padrao.png");
});

// --- IP do limite (o cliente não escolhe; a borda só repassa o visitante com a chave)

function depsIp(chaveBorda?: string) {
  const ips: string[] = [];
  const { d } = deps();
  return {
    ips,
    d: {
      ...d,
      chaveBorda,
      servicoObterConvite: (_c: string, _a: null, ip: string) => {
        ips.push(ip);
        return Promise.resolve({ data: resumo, error: null });
      },
    },
  };
}
const reqH = (h: Record<string, string>) =>
  new Request("http://local/gerar_previa_convite?codigo=FIRMA7KQ2", { headers: h });

Deno.test("x-forwarded-for forjado pelo cliente não muda a chave do limite", async () => {
  const { d, ips } = depsIp();
  const plataforma = { "cf-connecting-ip": "198.51.100.4" };
  await tratarPrevia(reqH(plataforma), d);
  await tratarPrevia(reqH({ ...plataforma, "x-forwarded-for": "1.2.3.4, 198.51.100.4" }), d);
  const esperado = await hashIp("198.51.100.4");
  assertEquals(ips, [esperado, esperado]);
});

Deno.test("borda com a chave repassa o IP do visitante; sem a chave, vale o da plataforma", async () => {
  const borda = {
    "cf-connecting-ip": "2a06:98c0:3600::103",
    "x-cota-ip-visitante": "203.0.113.50",
    "x-cota-chave-borda": "chave-teste",
  };
  const comChave = depsIp("chave-teste");
  await tratarPrevia(reqH(borda), comChave.d);
  assertEquals(comChave.ips, [await hashIp("203.0.113.50")]);
  const semChave = depsIp();
  await tratarPrevia(reqH(borda), semChave.d);
  assertEquals(semChave.ips, [await hashIp("2a06:98c0:3600::103")]);
});
