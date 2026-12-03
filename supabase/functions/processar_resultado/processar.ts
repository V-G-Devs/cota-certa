// Lógica pura da Edge `processar_resultado` (F11.7): usa `conferirLista` do domínio F01
// e aplica a conferência no banco por `interno.aplicar_resultado`.
import {
  type ConferenciaLista,
  conferirLista,
  type Contagens,
  type JogoSelado,
} from "../_shared/dominio/conferencia.ts";

export type JogoEntradaConferencia = {
  jogo_id: string;
  ordem: number;
  dezenas: number[];
  registrado: boolean;
  dezenas_reais: number[] | null;
  registro_versao: number | null;
};

export type EntradaConferencia = {
  bolao_id: string;
  resultado_id: string;
  sorteadas: number[];
  jogos: JogoEntradaConferencia[];
};

export type ConferenciaRpc = {
  jogo_id: string;
  registro_versao: number | null;
  acertos: number;
  contagens: Contagens;
  vale_para_premio: boolean;
};

export type RpcServico = (
  nome: "ler_entrada_conferencia" | "aplicar_resultado",
  params: Record<string, unknown>,
) => Promise<unknown>;

export type ResultadoProcessamento = {
  bolaoId: string;
  ok: boolean;
  erro?: string;
};

export function paraJogosSelados(entrada: EntradaConferencia): JogoSelado[] {
  return entrada.jogos.map((j) => ({
    ordem: j.ordem,
    dezenas: j.registrado && j.dezenas_reais ? j.dezenas_reais : j.dezenas,
    registrado: j.registrado,
  }));
}

export function paraConferenciaRpc(
  entrada: EntradaConferencia,
  conferencia: ConferenciaLista,
): ConferenciaRpc[] {
  const porOrdem = new Map<number, JogoEntradaConferencia>();
  for (const j of entrada.jogos) {
    porOrdem.set(j.ordem, j);
  }
  return conferencia.jogos.map((cj) => {
    const origem = porOrdem.get(cj.ordem);
    if (!origem) {
      throw new Error("conferencia_inconsistente");
    }
    return {
      jogo_id: origem.jogo_id,
      registro_versao: origem.registro_versao,
      acertos: cj.acertos,
      contagens: cj.contagens,
      vale_para_premio: cj.valeParaPremio,
    };
  });
}

export async function processarBolao(
  rpc: RpcServico,
  bolaoId: string,
  resultadoId: string,
): Promise<ResultadoProcessamento> {
  try {
    const entrada = (await rpc("ler_entrada_conferencia", {
      p_bolao_id: bolaoId,
      p_resultado_id: resultadoId,
    })) as EntradaConferencia;
    const conferido = conferirLista(paraJogosSelados(entrada), entrada.sorteadas);
    const payload = paraConferenciaRpc(entrada, conferido);
    await rpc("aplicar_resultado", {
      p_bolao_id: bolaoId,
      p_resultado_id: resultadoId,
      p_conferencia: payload,
    });
    return { bolaoId, ok: true };
  } catch (erro) {
    const msg = erro instanceof Error ? erro.message : "erro_interno";
    return { bolaoId, ok: false, erro: msg };
  }
}

function tokenIgual(a: string, b: string): boolean {
  const enc = new TextEncoder();
  const ba = enc.encode(a);
  const bb = enc.encode(b);
  const tamanho = Math.max(ba.length, bb.length);
  let diff = ba.length ^ bb.length;
  for (let i = 0; i < tamanho; i++) {
    diff |= (ba[i] ?? 0) ^ (bb[i] ?? 0);
  }
  return diff === 0;
}

function jsonResposta(status: number, corpo: unknown): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

export function criarHandler(deps: {
  tokenTarefas: string;
  rpc: RpcServico;
}): (req: Request) => Promise<Response> {
  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") {
      return jsonResposta(405, { codigo: "metodo_nao_permitido" });
    }

    const auth = req.headers.get("Authorization") ?? "";
    const recebido = auth.startsWith("Bearer ") ? auth.slice(7) : "";
    if (!deps.tokenTarefas || !recebido || !tokenIgual(recebido, deps.tokenTarefas)) {
      return jsonResposta(401, { codigo: "nao_autorizado" });
    }

    let corpo: { itens?: Array<{ bolao_id?: unknown; resultado_id?: unknown }> };
    try {
      corpo = await req.json();
    } catch {
      return jsonResposta(400, { codigo: "corpo_invalido" });
    }

    if (!Array.isArray(corpo.itens)) {
      return jsonResposta(400, { codigo: "campo_invalido" });
    }

    const resultados: ResultadoProcessamento[] = [];
    for (const item of corpo.itens) {
      if (
        typeof item?.bolao_id !== "string" ||
        !item.bolao_id ||
        typeof item?.resultado_id !== "string" ||
        !item.resultado_id
      ) {
        resultados.push({
          bolaoId: typeof item?.bolao_id === "string" ? item.bolao_id : "",
          ok: false,
          erro: "campo_invalido",
        });
        continue;
      }
      resultados.push(await processarBolao(deps.rpc, item.bolao_id, item.resultado_id));
    }

    return jsonResposta(200, { resultados });
  };
}
