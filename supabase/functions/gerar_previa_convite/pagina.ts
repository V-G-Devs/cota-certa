// Página /b/CODIGO na borda (Pages Function do Cloudflare Pages, reconciliação item 25): pede a
// prévia à Edge gerar_previa_convite e injeta as metatags no index.html do app. Sem I/O próprio.
// Falhou ou não existe: serve o index com as metatags padrão (o app mostra o erro).
import { normalizarCodigo } from "../obter_convite/convite.ts";
import { injetarMetatags, type Previa } from "./previa.ts";

export type DependenciasPagina = {
  urlFuncaoPrevia: string;
  /** index.html estático do app (env.ASSETS na Pages Function). */
  buscarIndex: () => Promise<Response>;
  buscar: (r: Request) => Promise<Response>;
};

export async function tratarPaginaConvite(
  req: Request,
  codigoBruto: string,
  d: DependenciasPagina,
): Promise<Response> {
  const index = await d.buscarIndex();
  const html = await index.text();
  const cabecalhos = {
    "content-type": "text/html; charset=utf-8",
    "cache-control": "public, max-age=300",
  };
  const codigo = normalizarCodigo(codigoBruto);
  let previa: Previa | null = null;
  try {
    const alvo = new URL(d.urlFuncaoPrevia);
    alvo.searchParams.set("codigo", codigo);
    const ip = req.headers.get("cf-connecting-ip") ?? "";
    const r = await d.buscar(new Request(alvo, { headers: ip ? { "x-forwarded-for": ip } : {} }));
    if (r.ok) previa = await r.json() as Previa;
  } catch {
    previa = null;
  }
  if (!previa) return new Response(html, { status: 200, headers: cabecalhos });
  const url = `${new URL(req.url).origin}/b/${codigo}`;
  return new Response(injetarMetatags(html, previa, url), { status: 200, headers: cabecalhos });
}
