// Lógica pura e handler HTTP da Edge `painel_resultado` (F11.9): porta da equipe para X09.
// Tira o operador do JWT (nunca do corpo) e oculta dezenas de versões não confirmadas pelo operador (L-70).

export class ErroPainel extends Error {
  readonly codigo: string;
  readonly status: number;

  constructor(codigo: string, status = 409, mensagem?: string) {
    super(mensagem ?? codigo);
    this.name = "ErroPainel";
    this.codigo = codigo;
    this.status = status;
  }
}

export type VersaoBanco = {
  id: string;
  versao: number;
  estado: string;
  origem: string;
  dezenas: number[];
  faixas: Record<string, unknown>;
  criado_em: string;
  confirmado_em: string | null;
  motivo_divergencia: string | null;
  confirmacoes: number;
  confirmado_pelo_operador: boolean;
};

export type ResultadoRegistro = {
  id: string;
  concurso_id: string;
  versao: number;
  estado: string;
  origem: string;
  dezenas: number[];
  faixas: Record<string, unknown>;
  criado_em: string;
  confirmado_em: string | null;
  motivo_divergencia: string | null;
};

export type VersaoListagem = {
  id: string;
  versao: number;
  estado: string;
  origem: string;
  faixas: Record<string, unknown>;
  criado_em: string;
  confirmado_em: string | null;
  motivo_divergencia: string | null;
  confirmacoes: number;
  confirmado_pelo_operador: boolean;
  dezenas?: number[];
};

export type DepsPainel = {
  /** `aal` vem das claims do JWT verificado; o painel só aceita `aal2` (MFA, F15.6). */
  resolverUsuario(jwt: string): Promise<{ authId: string; perfilId: string; aal: unknown } | null>;
  temPapelResultado(perfilId: string): Promise<boolean>;
  listarVersoes(concursoId: string, operadorId: string): Promise<VersaoBanco[]>;
  proporResultado(args: {
    concursoId: string;
    operadorId: string;
    dezenas: number[];
    faixas: Record<string, unknown>;
    motivoDivergencia: string | null;
  }): Promise<ResultadoRegistro>;
  confirmarResultado(args: {
    resultadoId: string;
    operadorId: string;
    dezenas: number[];
    faixas: Record<string, unknown>;
    /** Chave da ação de confirmar: o reenvio com a mesma chave devolve o resultado da primeira vez. */
    chave: string | null;
  }): Promise<ResultadoRegistro>;
  dispararProcessamento(concursoId: string): Promise<void>;
};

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

export async function autorizar(
  deps: Pick<DepsPainel, "resolverUsuario" | "temPapelResultado">,
  jwt: string,
): Promise<{ operadorId: string }> {
  const usuario = await deps.resolverUsuario(jwt);
  if (!usuario) {
    throw new ErroPainel("nao_autenticado", 401);
  }
  if (usuario.aal !== "aal2") {
    throw new ErroPainel("mfa_exigido", 403);
  }
  const autorizado = await deps.temPapelResultado(usuario.perfilId);
  if (!autorizado) {
    throw new ErroPainel("sem_permissao", 403);
  }
  return { operadorId: usuario.perfilId };
}

function projetarVersao(v: VersaoBanco): VersaoListagem {
  const base: VersaoListagem = {
    id: v.id,
    versao: v.versao,
    estado: v.estado,
    origem: v.origem,
    faixas: v.faixas ?? {},
    criado_em: v.criado_em,
    confirmado_em: v.confirmado_em,
    motivo_divergencia: v.motivo_divergencia,
    confirmacoes: v.confirmacoes,
    confirmado_pelo_operador: v.confirmado_pelo_operador,
  };
  if (v.confirmado_pelo_operador) {
    base.dezenas = v.dezenas;
  }
  return base;
}

function dezenasValidasEntrada(v: unknown): v is number[] {
  return Array.isArray(v) && v.every((d) => typeof d === "number" && Number.isInteger(d));
}

function objetoJson(v: unknown): Record<string, unknown> {
  if (v === undefined || v === null) return {};
  if (typeof v !== "object" || Array.isArray(v)) {
    throw new ErroPainel("faixas_invalidas", 409);
  }
  return v as Record<string, unknown>;
}

export function criarHandler(deps: DepsPainel): (req: Request) => Promise<Response> {
  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") {
      return new Response("ok", { status: 200, headers: CORS });
    }
    if (req.method !== "POST") {
      return jsonResposta(405, { codigo: "metodo_nao_permitido" });
    }

    const auth = req.headers.get("authorization") ?? "";
    if (!auth.startsWith("Bearer ")) {
      return jsonResposta(401, { codigo: "nao_autenticado" });
    }
    const jwt = auth.slice(7).trim();
    if (!jwt) {
      return jsonResposta(401, { codigo: "nao_autenticado" });
    }

    let operadorId: string;
    try {
      ({ operadorId } = await autorizar(deps, jwt));
    } catch (erro) {
      if (erro instanceof ErroPainel) {
        return jsonResposta(erro.status, { codigo: erro.codigo });
      }
      return jsonResposta(500, { codigo: "erro_interno" });
    }

    let corpo: Record<string, unknown>;
    try {
      const parsed = await req.json();
      if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) {
        return jsonResposta(400, { codigo: "corpo_invalido" });
      }
      corpo = parsed as Record<string, unknown>;
    } catch {
      return jsonResposta(400, { codigo: "corpo_invalido" });
    }

    try {
      if (corpo.acao === "listar") {
        if (typeof corpo.concurso_id !== "string" || !corpo.concurso_id) {
          return jsonResposta(400, { codigo: "campo_invalido" });
        }
        const versoes = await deps.listarVersoes(corpo.concurso_id, operadorId);
        return jsonResposta(200, { versoes: versoes.map(projetarVersao) });
      }

      if (corpo.acao === "propor") {
        if (
          typeof corpo.concurso_id !== "string" ||
          !corpo.concurso_id ||
          !dezenasValidasEntrada(corpo.dezenas)
        ) {
          return jsonResposta(400, { codigo: "campo_invalido" });
        }
        const motivo = typeof corpo.motivo_divergencia === "string"
          ? corpo.motivo_divergencia
          : null;
        const resultado = await deps.proporResultado({
          concursoId: corpo.concurso_id,
          operadorId,
          dezenas: corpo.dezenas,
          faixas: objetoJson(corpo.faixas),
          motivoDivergencia: motivo,
        });
        return jsonResposta(200, { resultado });
      }

      if (corpo.acao === "confirmar") {
        if (
          typeof corpo.resultado_id !== "string" ||
          !corpo.resultado_id ||
          !dezenasValidasEntrada(corpo.dezenas) ||
          !(corpo.chave === undefined || corpo.chave === null ||
            (typeof corpo.chave === "string" && corpo.chave.length >= 8 &&
              corpo.chave.length <= 200))
        ) {
          return jsonResposta(400, { codigo: "campo_invalido" });
        }
        const resultado = await deps.confirmarResultado({
          resultadoId: corpo.resultado_id,
          operadorId,
          dezenas: corpo.dezenas,
          faixas: objetoJson(corpo.faixas),
          chave: typeof corpo.chave === "string" ? corpo.chave : null,
        });
        if (resultado.estado === "oficial") {
          try {
            await deps.dispararProcessamento(resultado.concurso_id);
          } catch {
            // Cron de processamento cobre em até 1 minuto se o disparo imediato falhar.
          }
        }
        return jsonResposta(200, { resultado });
      }

      return jsonResposta(400, { codigo: "acao_invalida" });
    } catch (erro) {
      if (erro instanceof ErroPainel) {
        return jsonResposta(erro.status, { codigo: erro.codigo });
      }
      return jsonResposta(500, { codigo: "erro_interno" });
    }
  };
}
