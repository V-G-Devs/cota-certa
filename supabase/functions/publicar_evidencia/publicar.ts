// Lógica pura e handler HTTP da Edge `publicar_evidencia` (F10.4).
// Valida magic bytes, recalcula SHA-256 no servidor, borra o código de controle e registra no banco.
import { sha256Hex } from "../_shared/dominio/hash.ts";
import {
  type Area,
  areaValida,
  borrarArea,
  detectarMime,
  dimensoesImagem,
  MAX_PIXELS,
} from "./imagem.ts";

export const TAMANHO_MAX_BYTES = 15_728_640; // 15 MiB
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const HEX64_RE = /^[0-9a-f]{64}$/i;

export class ErroPublicacao extends Error {
  readonly codigo: string;
  constructor(codigo: string, mensagem?: string) {
    super(mensagem ?? codigo);
    this.name = "ErroPublicacao";
    this.codigo = codigo;
  }
}

export type ArquivoMeta = {
  arquivo_id: string;
  bucket: string;
  storage_key: string;
  mime: string;
  bytes: number;
  hash_hex: string;
};

export type PedidoPublicar = {
  bolao_id: string;
  arquivo_id: string;
  path: string;
  sha256_cliente: string;
  jogo_ids: string[];
  origem_captura: "camera" | "galeria" | null;
  area_codigo: Area;
  substitui_id?: string | null;
};

export type RegistroBilhete = {
  bolao_id: string;
  ator: string;
  original: ArquivoMeta;
  redigido: ArquivoMeta;
  hash_hex: string;
  jogo_ids: string[];
  origem_captura: "camera" | "galeria" | null;
  substitui_id: string | null;
};

export type ResultadoBilhete = {
  bilhete_id: string;
  recebido_em: string;
  classificacao: "no_prazo" | "apos_limite" | "apos_sorteio";
  evento_seq: number;
  duplicado: boolean;
};

export type DepsPublicar = {
  /** Papel de organizador ou co-organizador e bolão selado; lança ErroPublicacao do banco. */
  autorizarNoBanco(bolaoId: string, ator: string): Promise<void>;
  /** O original com este arquivo_id já pertence a um bilhete (nunca pode ser apagado). */
  originalRegistrado(arquivoId: string): Promise<boolean>;
  baixar(path: string): Promise<Uint8Array>;
  apagar(path: string): Promise<void>;
  apagarPublico(path: string): Promise<void>;
  enviarPublico(path: string, bytes: Uint8Array): Promise<void>;
  registrar(args: RegistroBilhete): Promise<ResultadoBilhete>;
  novoId?(): string;
};

export async function publicar(
  pedido: PedidoPublicar,
  ator: string,
  deps: DepsPublicar,
): Promise<ResultadoBilhete> {
  if (
    !UUID_RE.test(pedido.bolao_id) ||
    !UUID_RE.test(pedido.arquivo_id) ||
    !pedido.path.startsWith(`${pedido.bolao_id}/${pedido.arquivo_id}.`)
  ) {
    throw new ErroPublicacao("campo_invalido");
  }
  if (!areaValida(pedido.area_codigo)) {
    throw new ErroPublicacao("area_codigo_obrigatoria");
  }
  if (!Array.isArray(pedido.jogo_ids) || pedido.jogo_ids.length === 0) {
    throw new ErroPublicacao("jogo_fora_da_lista");
  }
  if (
    pedido.origem_captura !== null &&
    pedido.origem_captura !== "camera" &&
    pedido.origem_captura !== "galeria"
  ) {
    throw new ErroPublicacao("campo_invalido");
  }
  if (!HEX64_RE.test(pedido.sha256_cliente)) {
    throw new ErroPublicacao("hash_divergente");
  }

  // Só quem pode enviar evidência neste bolão chega ao Storage (nem leitura nem remoção antes disso).
  await deps.autorizarNoBanco(pedido.bolao_id, ator);

  // Original que já é evidência de um bilhete nunca é apagado por esta Edge.
  const apagarOriginalNaoRegistrado = async () => {
    if (!(await deps.originalRegistrado(pedido.arquivo_id))) {
      await deps.apagar(pedido.path);
    }
  };

  const bytes = await deps.baixar(pedido.path);

  if (bytes.length === 0 || bytes.length > TAMANHO_MAX_BYTES) {
    await apagarOriginalNaoRegistrado();
    throw new ErroPublicacao("arquivo_grande_demais");
  }

  const mime = detectarMime(bytes);
  if (!mime) {
    await apagarOriginalNaoRegistrado();
    throw new ErroPublicacao("formato_nao_suportado");
  }

  // Decodificar acima do teto estoura a memória da Edge: recusa pelo cabeçalho, antes de abrir.
  const dims = dimensoesImagem(bytes);
  if (!dims) {
    await apagarOriginalNaoRegistrado();
    throw new ErroPublicacao("formato_nao_suportado");
  }
  if (dims.largura * dims.altura > MAX_PIXELS) {
    await apagarOriginalNaoRegistrado();
    throw new ErroPublicacao("imagem_grande_demais");
  }

  const hashServidor = await sha256Hex(bytes);
  if (hashServidor !== pedido.sha256_cliente.toLowerCase()) {
    await apagarOriginalNaoRegistrado();
    throw new ErroPublicacao("hash_divergente");
  }

  let borrada: Uint8Array;
  try {
    borrada = await borrarArea(bytes, pedido.area_codigo);
  } catch {
    await apagarOriginalNaoRegistrado();
    throw new ErroPublicacao("formato_nao_suportado");
  }

  // A versão borrada é outro arquivo, com id e caminho próprios (<bolao_id>/<arquivo_id>.jpg):
  // não colide com o storage_key do original nem sobrescreve a versão de outro bilhete.
  const redigidoId = deps.novoId ? deps.novoId() : crypto.randomUUID();
  const hashBorrada = await sha256Hex(borrada);
  const pathPublico = `${pedido.bolao_id}/${redigidoId}.jpg`;
  await deps.enviarPublico(pathPublico, borrada);

  let resultado: ResultadoBilhete;
  try {
    resultado = await deps.registrar({
      bolao_id: pedido.bolao_id,
      ator,
      original: {
        arquivo_id: pedido.arquivo_id,
        bucket: "bilhetes-originais",
        storage_key: pedido.path,
        mime,
        bytes: bytes.length,
        hash_hex: hashServidor,
      },
      redigido: {
        arquivo_id: redigidoId,
        bucket: "bilhetes-publicos",
        storage_key: pathPublico,
        mime: "image/jpeg",
        bytes: borrada.length,
        hash_hex: hashBorrada,
      },
      hash_hex: hashServidor,
      jogo_ids: pedido.jogo_ids,
      origem_captura: pedido.origem_captura,
      substitui_id: pedido.substitui_id ?? null,
    });
  } catch (erro) {
    // Nada foi registrado: a borrada e o original desta tentativa não ficam soltos no Storage.
    if (erro instanceof ErroPublicacao) {
      await deps.apagarPublico(pathPublico);
      await apagarOriginalNaoRegistrado();
    }
    throw erro;
  }

  if (resultado.duplicado) {
    // Mesma foto já registrada: vale o bilhete existente; os objetos desta tentativa sobram.
    await deps.apagarPublico(pathPublico);
    await apagarOriginalNaoRegistrado();
  }
  return resultado;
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
  if (codigo === "bolao_inexistente") return 404;
  if (codigo === "lista_nao_selada" || codigo === "estado_invalido") return 409;
  return 400;
}

export type DepsHandlerPublicar = DepsPublicar & {
  resolverAtor(jwt: string): Promise<string | null>;
};

export function criarHandler(
  deps: DepsHandlerPublicar,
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

    let corpo: Partial<PedidoPublicar>;
    try {
      corpo = await req.json();
    } catch {
      return jsonResposta(400, { codigo: "corpo_invalido" });
    }

    if (
      typeof corpo?.bolao_id !== "string" ||
      typeof corpo?.arquivo_id !== "string" ||
      typeof corpo?.path !== "string" ||
      typeof corpo?.sha256_cliente !== "string" ||
      !Array.isArray(corpo?.jogo_ids)
    ) {
      return jsonResposta(400, { codigo: "campo_invalido" });
    }

    try {
      const res = await publicar(
        {
          bolao_id: corpo.bolao_id,
          arquivo_id: corpo.arquivo_id,
          path: corpo.path,
          sha256_cliente: corpo.sha256_cliente,
          jogo_ids: corpo.jogo_ids as string[],
          origem_captura: (corpo.origem_captura ?? null) as "camera" | "galeria" | null,
          area_codigo: corpo.area_codigo as Area,
          substitui_id: corpo.substitui_id ?? null,
        },
        ator,
        deps,
      );
      return jsonResposta(200, {
        bilhete_id: res.bilhete_id,
        recebido_em: res.recebido_em,
        classificacao: res.classificacao,
        duplicado: res.duplicado,
      });
    } catch (erro) {
      if (erro instanceof ErroPublicacao) {
        return jsonResposta(statusDoCodigo(erro.codigo), { codigo: erro.codigo });
      }
      return jsonResposta(500, { codigo: "erro_inesperado" });
    }
  };
}
