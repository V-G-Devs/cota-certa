import { CORS } from "../painel_resultado/acoes.ts";

export class ErroPainel extends Error {
  constructor(readonly codigo: string, readonly status = 409) {
    super(codigo);
  }
}

export type DepsPainel = {
  resolverUsuario(jwt: string): Promise<{ perfilId: string; aal: unknown } | null>;
  temPapelTriagem(perfilId: string): Promise<boolean>;
  listar(
    entrada: { operadorId: string; estado: string | null; antesDe: string | null },
  ): Promise<readonly unknown[]>;
  ler(entrada: Referencia): Promise<unknown>;
  triar(
    entrada: Referencia & {
      versao: number;
      estado: string;
      responsavelId: string | null;
      prioridade: string;
      notaInterna: string | null;
    },
  ): Promise<number>;
};

type Referencia = { operadorId: string; ocorrenciaId: string; motivo: string };

export async function autorizar(
  deps: Pick<DepsPainel, "resolverUsuario" | "temPapelTriagem">,
  jwt: string,
): Promise<{ operadorId: string }> {
  const usuario = await deps.resolverUsuario(jwt);
  if (!usuario) throw new ErroPainel("nao_autenticado", 401);
  if (usuario.aal !== "aal2") throw new ErroPainel("mfa_exigido", 403);
  if (!await deps.temPapelTriagem(usuario.perfilId)) throw new ErroPainel("sem_permissao", 403);
  return { operadorId: usuario.perfilId };
}

function resposta(status: number, corpo: unknown): Response {
  return Response.json(corpo, { status, headers: CORS });
}

function uuid(valor: unknown): valor is string {
  return typeof valor === "string" && /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(valor);
}

export function criarHandler(deps: DepsPainel): (req: Request) => Promise<Response> {
  return async (req) => {
    if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
    if (req.method !== "POST") return resposta(405, { codigo: "metodo_nao_permitido" });

    const jwt = req.headers.get("authorization")?.match(/^Bearer\s+(\S+)$/i)?.[1];
    if (!jwt) return resposta(401, { codigo: "nao_autenticado" });

    try {
      const { operadorId } = await autorizar(deps, jwt);
      const corpo = await req.json().catch(() => null);
      if (!corpo || typeof corpo !== "object" || Array.isArray(corpo)) {
        return resposta(400, { codigo: "corpo_invalido" });
      }

      const { acao, motivo, estado, versao, prioridade } = corpo;
      const campoInvalido = { codigo: "campo_invalido" };
      if (acao === "listar") {
        const antesDe = corpo.antes_de ?? null;
        if (
          (estado != null && typeof estado !== "string") ||
          (antesDe !== null &&
            (typeof antesDe !== "string" || !Number.isFinite(Date.parse(antesDe))))
        ) {
          return resposta(400, campoInvalido);
        }
        const ocorrencias = await deps.listar({ operadorId, estado: estado ?? null, antesDe });
        return resposta(200, { ocorrencias });
      }

      if (acao !== "ler" && acao !== "triar") return resposta(400, { codigo: "acao_invalida" });
      if (!uuid(corpo.ocorrencia_id) || typeof motivo !== "string") {
        return resposta(400, campoInvalido);
      }
      const ref = { operadorId, ocorrenciaId: corpo.ocorrencia_id, motivo };
      if (acao === "ler") return resposta(200, { ocorrencia: await deps.ler(ref) });

      const responsavelId = corpo.responsavel_id ?? null;
      const notaInterna = corpo.nota_interna ?? null;
      if (
        !Number.isInteger(versao) || versao < 1 || versao > 2147483647 ||
        typeof estado !== "string" || typeof prioridade !== "string" ||
        (responsavelId !== null && !uuid(responsavelId)) ||
        (notaInterna !== null && typeof notaInterna !== "string")
      ) {
        return resposta(400, campoInvalido);
      }
      return resposta(200, {
        versao: await deps.triar({
          ...ref,
          versao,
          estado,
          prioridade,
          responsavelId,
          notaInterna,
        }),
      });
    } catch (erro) {
      if (erro instanceof ErroPainel) return resposta(erro.status, { codigo: erro.codigo });
      return resposta(500, { codigo: "erro_interno" });
    }
  };
}
