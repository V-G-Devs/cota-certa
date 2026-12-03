// Edge `gerar_previa_convite` (F05.3), sem I/O: dados Open Graph do convite /b/CODIGO (prévia do
// WhatsApp, C01) e metatags para a Pages Function. Nunca leva nome de participante nem telefone.
import { ipDoCliente } from "../_shared/ip_cliente.ts";
import {
  hashIp,
  normalizarCodigo,
  type ResultadoRpc,
  type ResumoConvite,
} from "../obter_convite/convite.ts";

export type Previa = { titulo: string; descricao: string; imagem_url: string };

/** L-19: a URL da imagem muda quando a contagem muda bastante (de 5 em 5). */
export function versaoCapa(reservadas: number): number {
  return Math.floor(reservadas / 5);
}

/** 2500 → "R$ 25,00"; inteiros, sem float. */
export function formatarReais(ct: number): string {
  const reais = Math.trunc(ct / 100).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ".");
  return `R$ ${reais},${String(ct % 100).padStart(2, "0")}`;
}

const FUSO = "America/Sao_Paulo";

/** "30/12 às 18:00" no fuso do concurso. */
export function formatarPrazo(iso: string): string {
  const partes = new Intl.DateTimeFormat("pt-BR", {
    timeZone: FUSO,
    day: "2-digit",
    month: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    hourCycle: "h23",
  }).formatToParts(new Date(iso));
  const p = (t: string) => partes.find((x) => x.type === t)?.value ?? "";
  return `${p("day")}/${p("month")} às ${p("hour")}:${p("minute")}`;
}

export function reservadasDe(resumo: ResumoConvite): number {
  return (resumo.contagens?.reservadas ?? 0) + (resumo.contagens?.pagas ?? 0);
}

const RODAPE = "O app só organiza. O pagamento é direto com o organizador.";

export function montarPrevia(
  p: { codigo: string; resumo: ResumoConvite; urlFuncao: string },
): Previa {
  const b = p.resumo.bolao!;
  const reservadas = reservadasDe(p.resumo);
  let descricao: string;
  if (b.estado === "aberto") {
    descricao = `Cota de ${formatarReais(b.cota_ct ?? 0)} · ${reservadas} de ${
      b.total_cotas ?? 0
    } cotas reservadas · fecha em ${formatarPrazo(b.fecha_em)}. ${RODAPE}`;
  } else {
    descricao = `${b.estado === "cancelado" ? "Bolão cancelado" : "Bolão fechado"}. ${RODAPE}`;
  }
  return {
    titulo: b.nome,
    descricao,
    imagem_url: `${p.urlFuncao}?codigo=${encodeURIComponent(p.codigo)}&capa=1&v=${
      versaoCapa(reservadas)
    }`,
  };
}

export function escaparHtml(t: string): string {
  return t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}

/** Bloco de metatags Open Graph/Twitter, com todos os valores escapados. */
export function metatagsHtml(p: Previa, url: string): string {
  const m = (prop: string, v: string) => `<meta property="${prop}" content="${escaparHtml(v)}">`;
  return [
    m("og:type", "website"),
    m("og:site_name", "Cota Certa"),
    m("og:title", p.titulo),
    m("og:description", p.descricao),
    m("og:image", p.imagem_url),
    m("og:image:width", "1200"),
    m("og:image:height", "630"),
    m("og:url", url),
    `<meta name="twitter:card" content="summary_large_image">`,
    `<meta name="description" content="${escaparHtml(p.descricao)}">`,
  ].join("\n  ");
}

/** Troca o bloco padrão (entre `<!-- og:inicio -->` e `<!-- og:fim -->`) e o `<title>`. */
export function injetarMetatags(html: string, p: Previa, url: string): string {
  const bloco = `<!-- og:inicio -->\n  ${metatagsHtml(p, url)}\n  <!-- og:fim -->`;
  const comBloco = /<!-- og:inicio -->[\s\S]*?<!-- og:fim -->/.test(html)
    ? html.replace(/<!-- og:inicio -->[\s\S]*?<!-- og:fim -->/, () => bloco)
    : html.replace("</head>", () => `  ${bloco}\n</head>`);
  return comBloco.replace(
    /<title>[\s\S]*?<\/title>/,
    () => `<title>${escaparHtml(p.titulo)} · Cota Certa</title>`,
  );
}

// --- handler

export type DependenciasPrevia = {
  urlFuncao: string;
  urlPublica: string;
  /** Segredo `CHAVE_BORDA_PREVIA`: só com ele vale o IP do visitante repassado pela borda. */
  chaveBorda?: string;
  /** `public.servico_obter_convite` (mesmo limite por IP de obter_convite), sempre sem usuário. */
  servicoObterConvite: (codigo: string, authId: null, ipHash: string) => Promise<ResultadoRpc>;
  /** PNG 1200×630 da capa (og_edge). Pode falhar (wasm, fonte): cai na capa padrão. */
  gerarCapa: (resumo: ResumoConvite) => Promise<Response>;
};

const CORS = { "access-control-allow-origin": "*" };

function json(status: number, corpo: unknown, cache = "no-store"): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { ...CORS, "content-type": "application/json", "cache-control": cache },
  });
}

/** GET ?codigo= → {titulo, descricao, imagem_url}; `&capa=1` → PNG (ou 302 para a padrão). */
export async function tratarPrevia(req: Request, d: DependenciasPrevia): Promise<Response> {
  if (req.method !== "GET") return json(405, { erro: "metodo_invalido" });
  const url = new URL(req.url);
  const codigo = normalizarCodigo(url.searchParams.get("codigo") ?? "");
  if (codigo.length < 4 || codigo.length > 12) return json(404, { erro: "convite_inexistente" });
  const { data, error } = await d.servicoObterConvite(
    codigo,
    null,
    await hashIp(ipDoCliente(req, { chaveBorda: d.chaveBorda })),
  );
  if (error) return json(500, { erro: "erro_inesperado" });
  const resumo = data as ResumoConvite;
  if (resumo.situacao === "limite") return json(429, { erro: "muitas_tentativas" });
  if (resumo.situacao !== "ok") return json(404, { erro: "convite_inexistente" });

  if (url.searchParams.get("capa") === "1") {
    try {
      const png = await d.gerarCapa(resumo);
      const h = new Headers(png.headers);
      h.set("cache-control", "public, max-age=300");
      h.set("content-type", "image/png");
      return new Response(png.body, { status: 200, headers: h });
    } catch {
      return new Response(null, {
        status: 302,
        headers: { location: `${d.urlPublica}/og/convite-padrao.png` },
      });
    }
  }
  return json(200, montarPrevia({ codigo, resumo, urlFuncao: d.urlFuncao }), "public, max-age=300");
}
