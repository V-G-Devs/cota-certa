// Lógica pura e handler HTTP da Edge `autorizar_upload` (F10.3).
// Nunca grava URL assinada ou token em log.

export const TAMANHO_MAX_BYTES = 15_728_640; // 15 MiB

const EXTENSOES: Record<string, string> = {
  "image/jpeg": "jpg",
  "image/png": "png",
  "image/webp": "webp",
};

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export class ErroUpload extends Error {
  readonly codigo: string;
  constructor(codigo: string, mensagem?: string) {
    super(mensagem ?? codigo);
    this.name = "ErroUpload";
    this.codigo = codigo;
  }
}

export type PedidoAutorizar = {
  bolao_id: string;
  mime: string;
  bytes: number;
};

export type DepsAutorizar = {
  autorizarNoBanco(bolaoId: string, ator: string): Promise<void>;
  criarUrl(path: string): Promise<{ signedUrl: string; token: string }>;
  novoId(): string;
};

export type RespostaAutorizar = {
  arquivo_id: string;
  path: string;
  signed_url: string;
  token: string;
};

export async function autorizar(
  pedido: PedidoAutorizar,
  ator: string,
  deps: DepsAutorizar,
): Promise<RespostaAutorizar> {
  if (!pedido.bolao_id || !UUID_RE.test(pedido.bolao_id)) {
    throw new ErroUpload("campo_invalido");
  }
  const ext = EXTENSOES[pedido.mime];
  if (!ext) {
    throw new ErroUpload("formato_nao_suportado");
  }
  if (!Number.isSafeInteger(pedido.bytes) || pedido.bytes < 1) {
    throw new ErroUpload("campo_invalido");
  }
  if (pedido.bytes > TAMANHO_MAX_BYTES) {
    throw new ErroUpload("arquivo_grande_demais");
  }

  await deps.autorizarNoBanco(pedido.bolao_id, ator);

  const arquivoId = deps.novoId();
  const path = `${pedido.bolao_id}/${arquivoId}.${ext}`;
  const { signedUrl, token } = await deps.criarUrl(path);
  return {
    arquivo_id: arquivoId,
    path,
    signed_url: signedUrl,
    token,
  };
}

export const CORS: Record<string, string> = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, x-client-info, apikey, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
};

function jsonResposta(status: number, corpo: unknown): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { ...CORS, "content-type": "application/json" },
  });
}

function statusDoCodigo(codigo: string): number {
  if (codigo === "sem_permissao") return 403;
  if (codigo === "lista_nao_selada" || codigo === "estado_invalido") return 409;
  if (codigo === "bolao_inexistente") return 404;
  return 400;
}

export type DepsHandlerAutorizar = DepsAutorizar & {
  resolverAtor(jwt: string): Promise<string | null>;
};

export function criarHandler(
  deps: DepsHandlerAutorizar,
): (req: Request) => Promise<Response> {
  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") {
      return new Response("ok", { status: 200, headers: CORS });
    }
    if (req.method !== "POST") {
      return jsonResposta(405, { codigo: "metodo_nao_permitido" });
    }

    const auth = req.headers.get("authorization");
    if (!auth?.startsWith("Bearer ")) {
      return jsonResposta(401, { codigo: "nao_autenticado" });
    }
    const ator = await deps.resolverAtor(auth.slice(7));
    if (!ator) {
      return jsonResposta(401, { codigo: "nao_autenticado" });
    }

    let corpo: Partial<PedidoAutorizar>;
    try {
      corpo = await req.json();
    } catch {
      return jsonResposta(400, { codigo: "corpo_invalido" });
    }

    if (
      typeof corpo?.bolao_id !== "string" ||
      typeof corpo?.mime !== "string" ||
      typeof corpo?.bytes !== "number"
    ) {
      return jsonResposta(400, { codigo: "campo_invalido" });
    }

    try {
      const res = await autorizar(
        { bolao_id: corpo.bolao_id, mime: corpo.mime, bytes: corpo.bytes },
        ator,
        deps,
      );
      return jsonResposta(200, res);
    } catch (erro) {
      if (erro instanceof ErroUpload) {
        return jsonResposta(statusDoCodigo(erro.codigo), { codigo: erro.codigo });
      }
      return jsonResposta(500, { codigo: "erro_inesperado" });
    }
  };
}
