// Edge `desconectar_abacatepay` (F16.4). POST {} → desconecta a conexão aberta do organizador.
// Com cobranças abertas, o webhook e os segredos ficam até vencerem (a reconciliação ainda consulta
// com a chave e remove o webhook depois). Sem cobranças, tenta concluir a limpeza imediatamente.
import type { ClienteAbacatePay } from "../_shared/infra/abacatepay.ts";
import {
  ErroRegra,
  limparConexao,
  logFalhaLimpeza,
  paraResponse,
  type PortaConexao,
  type Resposta,
} from "../_shared/infra/conexao_abacatepay.ts";

export type DepsDesconectar = {
  porta: PortaConexao;
  clienteAbacatePay(chave: string): ClienteAbacatePay;
};

export async function desconectar(perfilId: string, deps: DepsDesconectar): Promise<Resposta> {
  const c = await deps.porta.conexaoAberta(perfilId);
  if (!c) return { status: 404, corpo: { codigo: "conexao_ausente" } };
  let abertas: number;
  try {
    abertas = await deps.porta.desconectar(c.id, "organizador");
  } catch (e) {
    if (e instanceof ErroRegra) return { status: 409, corpo: { codigo: e.codigo } };
    throw e;
  }
  if (abertas === 0) {
    try {
      await limparConexao(c, async () => {
        const segredos = await deps.porta.lerSegredos(c.id);
        return segredos ? deps.clienteAbacatePay(segredos.chave) : null;
      }, deps.porta);
    } catch (e) {
      logFalhaLimpeza("desconectar_abacatepay", e);
    }
  }
  return { status: 200, corpo: { status: "desconectada", cobrancas_abertas: abertas } };
}

export function criarHandler(
  deps: DepsDesconectar & { verificarJwt(jwt: string): Promise<string | null> },
): (req: Request) => Promise<Response> {
  return async (req) => {
    if (req.method === "OPTIONS") return paraResponse({ status: 200, corpo: "ok" });
    if (req.method !== "POST") {
      return paraResponse({ status: 405, corpo: { codigo: "metodo_invalido" } });
    }
    const auth = req.headers.get("authorization");
    const authId = auth?.startsWith("Bearer ") ? await deps.verificarJwt(auth.slice(7)) : null;
    const perfilId = authId ? await deps.porta.perfilDoAuth(authId) : null;
    if (!perfilId) return paraResponse({ status: 401, corpo: { codigo: "nao_autenticado" } });
    return paraResponse(await desconectar(perfilId, deps));
  };
}
