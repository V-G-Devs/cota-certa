import { injetarMetatags, type Metatags } from "./_metatags.ts";
import { CABECALHOS_SEGURANCA } from "./_seguranca.ts";

export type Contexto = {
  request: Request;
  params: { codigo?: string | string[] };
  env: {
    ASSETS: { fetch: (request: Request) => Promise<Response> };
    SUPABASE_URL?: string;
    CHAVE_BORDA_PREVIA?: string;
  };
};

type Buscar = (request: Request) => Promise<Response>;

// A Edge em partida a frio passa de 1,5 s; o robo do WhatsApp espera alguns segundos.
const PRAZO_PREVIA_MS = 3500;

async function buscarPrevia(ctx: Contexto, tipo: "b" | "v", buscar: Buscar, prazoMs: number) {
  const controller = new AbortController();
  let timer: ReturnType<typeof setTimeout> | undefined;
  try {
    const tarefa = async () => {
      const base = new URL(ctx.env.SUPABASE_URL!);
      if (base.protocol !== "https:" || base.username || base.password) throw new Error("url");
      const alvo = new URL(
        `/functions/v1/${tipo === "b" ? "gerar_previa_convite" : "verificar_cota"}`,
        base,
      );
      const codigo = ctx.params.codigo;
      alvo.searchParams.set("codigo", Array.isArray(codigo) ? codigo[0] : codigo ?? "");
      if (tipo === "v") alvo.searchParams.set("formato", "previa");
      const headers = new Headers({ accept: "application/json" });
      const ip = ctx.request.headers.get("cf-connecting-ip");
      if (ip && ctx.env.CHAVE_BORDA_PREVIA) {
        headers.set("x-cota-ip-visitante", ip);
        headers.set("x-cota-chave-borda", ctx.env.CHAVE_BORDA_PREVIA);
      }
      const resposta = await buscar(
        new Request(alvo, {
          headers,
          signal: controller.signal,
          redirect: "manual",
        }),
      );
      if (!resposta.ok || !resposta.body) {
        await resposta.body?.cancel();
        throw new Error("previa");
      }
      const leitor = resposta.body.getReader();
      const cancelar = () => {
        void leitor.cancel().catch(() => {});
      };
      controller.signal.addEventListener("abort", cancelar, { once: true });
      if (controller.signal.aborted) cancelar();
      let texto = "";
      let tamanho = 0;
      const decoder = new TextDecoder();
      try {
        while (true) {
          const { done, value } = await leitor.read();
          if (done) break;
          tamanho += value.byteLength;
          if (tamanho > 65536) throw new Error("previa_grande");
          texto += decoder.decode(value, { stream: true });
        }
        texto += decoder.decode();
      } finally {
        controller.signal.removeEventListener("abort", cancelar);
        await leitor.cancel();
      }
      const dados = JSON.parse(texto);
      if (
        !dados || typeof dados.titulo !== "string" || typeof dados.descricao !== "string" ||
        typeof dados.imagem_url !== "string" || !dados.titulo.trim()
      ) throw new Error("contrato");
      const imagem = new URL(dados.imagem_url);
      if (imagem.protocol !== "https:" || imagem.username || imagem.password) {
        throw new Error("imagem");
      }
      // Apenas os tres campos publicos: nunca serializar o payload inteiro.
      return { titulo: dados.titulo, descricao: dados.descricao, imagemUrl: dados.imagem_url };
    };
    return await Promise.race([
      tarefa(),
      new Promise<never>((_, rejeitar) => {
        timer = setTimeout(() => {
          rejeitar(new Error("timeout"));
          controller.abort();
        }, prazoMs);
      }),
    ]);
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
    controller.abort();
  }
}

export function criarPagina(
  tipo: "b" | "v",
  buscar: Buscar = fetch,
  prazoMs = PRAZO_PREVIA_MS,
) {
  return async (ctx: Contexto): Promise<Response> => {
    // Pages redireciona /index.html para /; a raiz serve o mesmo index sem 301.
    const [index, previa] = await Promise.all([
      ctx.env.ASSETS.fetch(new Request(new URL("/", ctx.request.url))),
      buscarPrevia(ctx, tipo, buscar, prazoMs),
    ]);
    const url = new URL(ctx.request.url);
    url.search = "";
    url.hash = "";
    const m: Metatags = {
      titulo: "Cota Certa · bolão entre amigos",
      descricao: "O app só organiza. O pagamento é direto com o organizador.",
      imagemUrl: new URL("/og/convite-padrao.png", url).href,
      ...previa,
      url: url.href,
    };
    return new Response(injetarMetatags(await index.text(), m), {
      status: index.status,
      headers: {
        ...CABECALHOS_SEGURANCA,
        "Content-Type": "text/html; charset=utf-8",
        // A generica nao fica em cache, para a proxima visita tentar a previa de novo.
        "Cache-Control": previa ? "public, max-age=60" : "no-store",
      },
    });
  };
}
