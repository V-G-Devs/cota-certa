// Pages Function do Cloudflare Pages para /b/CODIGO (reconciliação, item 25; F17.6 liga no deploy):
// o WhatsApp lê as metatags do convite no HTML servido. `wrangler pages deploy` publica esta pasta
// `functions/` junto com app/build/web. Variáveis da Pages: URL_FUNCAO_PREVIA (não é segredo) e o segredo CHAVE_BORDA_PREVIA (Infisical, D-17;
// o mesmo valor na Edge gerar_previa_convite), que libera o repasse do IP do visitante.
// Sem a variável, serve o app como está (metatags padrão da marca). Lógica testada em
// supabase/functions/gerar_previa_convite/pagina_test.ts.
import { tratarPaginaConvite } from "../../supabase/functions/gerar_previa_convite/pagina.ts";

type Contexto = {
  request: Request;
  params: { codigo?: string | string[] };
  env: {
    ASSETS: { fetch: (r: Request | string) => Promise<Response> };
    URL_FUNCAO_PREVIA?: string;
    CHAVE_BORDA_PREVIA?: string;
  };
};

export function onRequestGet(ctx: Contexto): Promise<Response> {
  const indexUrl = new URL("/", ctx.request.url).toString();
  if (!ctx.env.URL_FUNCAO_PREVIA) return ctx.env.ASSETS.fetch(indexUrl);
  const codigo = Array.isArray(ctx.params.codigo) ? ctx.params.codigo[0] : ctx.params.codigo ?? "";
  return tratarPaginaConvite(ctx.request, codigo, {
    urlFuncaoPrevia: ctx.env.URL_FUNCAO_PREVIA,
    chaveBorda: ctx.env.CHAVE_BORDA_PREVIA,
    buscarIndex: () => ctx.env.ASSETS.fetch(indexUrl),
    buscar: (r) => fetch(r),
  });
}
