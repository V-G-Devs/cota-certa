// Lógica pura da Edge de serviço `processar_lista` (F08.5).
// Só monta a candidata com o domínio F01/F07 e grava por `interno.montar_jogos`; nunca calcula selo.
import {
  type Formato,
  type ListaMontada,
  type ModoNumeros,
  montarJogos,
} from "../_shared/dominio/montagem.ts";
import { ordenarRanking, type VotoDezena } from "../_shared/dominio/ranking.ts";
import { compromissoSemente } from "../_shared/dominio/semente.ts";

export class ErroServico extends Error {
  readonly codigo: string;
  constructor(codigo: string, mensagem?: string) {
    super(mensagem ?? codigo);
    this.name = "ErroServico";
    this.codigo = codigo;
  }
}

export type EntradaBanco = {
  bolao_id: string;
  base: "provisoria" | "final";
  base_hash: string;
  semente_hex: string;
  compromisso_hex: string;
  formato: Formato;
  modo_numeros: ModoNumeros;
  orcamento_ct: number;
  preco_base_ct: number;
  universo: number;
  dezenas_max: number;
  limites_canal?: Record<string, unknown>;
  ranking: VotoDezena[];
  jogos_manuais: number[][];
  algoritmo_versao: string;
};

export type PedidoMontagem = {
  bolao_id: string;
  base: "provisoria" | "final";
};

export type DepsProcessar = {
  lerEntrada(id: string): Promise<EntradaBanco>;
  gravar(id: string, base: string, baseHashHex: string, lista: ListaMontada): Promise<string>;
};

export function listaParaBanco(lista: ListaMontada): Record<string, unknown> {
  const resumo: Record<string, unknown> = {
    dezenas_sugeridas_usadas: lista.dezenasRankingUsadas,
    surpresinha: lista.jogos
      .filter((jogo) => jogo.origem === "surpresinha")
      .map((jogo) => ({ contexto: jogo.contexto, quantidade: 1, ordens: [jogo.ordem] })),
  };
  if (lista.motivoSobra) {
    resumo.motivo_sobra = lista.motivoSobra;
  }
  return {
    formato: lista.formato,
    custo_ct: lista.custoCt,
    sobra_ct: lista.sobraCt,
    resumo,
    jogos: lista.jogos.map((j) => ({
      ordem: j.ordem,
      dezenas: j.dezenas,
      custo_ct: j.custoCt,
      origem: j.origem,
    })),
  };
}

function extrairMaxJogos(limites?: Record<string, unknown>): number | undefined {
  if (!limites) return undefined;
  const loterica = limites.loterica as Record<string, unknown> | undefined;
  const valor = loterica?.max_jogos ?? limites.max_jogos;
  return typeof valor === "number" && Number.isSafeInteger(valor) ? valor : undefined;
}

async function executarUmaVez(
  pedido: PedidoMontagem,
  deps: DepsProcessar,
): Promise<{ lista_id: string; jogos: number }> {
  const entrada = await deps.lerEntrada(pedido.bolao_id);

  // Confere o compromisso da semente antes de montar ou gravar qualquer dado (D-13.12).
  const compromissoCalculado = await compromissoSemente(entrada.bolao_id, entrada.semente_hex);
  if (compromissoCalculado !== entrada.compromisso_hex.toLowerCase()) {
    throw new ErroServico("semente_nao_confere");
  }

  const rankingOrdenado = entrada.modo_numeros === "sugestoes"
    ? await ordenarRanking(entrada.ranking ?? [], entrada.semente_hex)
    : [];

  const lista = await montarJogos({
    formato: entrada.formato,
    modoNumeros: entrada.modo_numeros,
    orcamentoCt: entrada.orcamento_ct,
    precoBaseCt: entrada.preco_base_ct,
    maxDezenas: entrada.dezenas_max,
    maxJogos: extrairMaxJogos(entrada.limites_canal),
    universo: entrada.universo,
    sementeHex: entrada.semente_hex,
    ranking: rankingOrdenado,
    jogosManuais: entrada.jogos_manuais ?? [],
  });

  if (lista.situacao !== "ok" && lista.situacao !== "orcamento_insuficiente") {
    throw new ErroServico(lista.situacao);
  }

  const listaId = await deps.gravar(entrada.bolao_id, entrada.base, entrada.base_hash, lista);
  return { lista_id: listaId, jogos: lista.jogos.length };
}

export async function processar(
  pedido: PedidoMontagem,
  deps: DepsProcessar,
): Promise<{ lista_id: string; jogos: number }> {
  try {
    return await executarUmaVez(pedido, deps);
  } catch (erro) {
    if (erro instanceof ErroServico && erro.codigo === "base_mudou") {
      // Relê a entrada e tenta uma única vez antes de devolver 409.
      return await executarUmaVez(pedido, deps);
    }
    throw erro;
  }
}

/** Comparação em tempo constante para o segredo de serviço (evita vazar prefixo). */
export function tokenIgual(a: string, b: string): boolean {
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

const CODIGOS_CONFLITO = new Set([
  "semente_nao_confere",
  "base_mudou",
  "estado_invalido",
  "base_final_pendente",
  "jogos_repetidos",
  "orcamento_excedido",
  "sobra_invalida",
  "custo_invalido",
  "jogo_invalido",
]);

function jsonResposta(corpo: unknown, status: number): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

export function criarHandler(deps: {
  tokenServico: string;
  processarPedido: (pedido: PedidoMontagem) => Promise<{ lista_id: string; jogos: number }>;
}): (req: Request) => Promise<Response> {
  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") {
      return jsonResposta({ codigo: "metodo_nao_permitido" }, 405);
    }

    const auth = req.headers.get("Authorization") ?? "";
    const recebido = auth.startsWith("Bearer ") ? auth.slice(7) : "";
    if (!deps.tokenServico || !recebido || !tokenIgual(recebido, deps.tokenServico)) {
      return jsonResposta({ codigo: "nao_autorizado" }, 401);
    }

    let corpo: Partial<PedidoMontagem>;
    try {
      corpo = await req.json();
    } catch {
      return jsonResposta({ codigo: "corpo_invalido" }, 400);
    }

    if (
      typeof corpo.bolao_id !== "string" ||
      !corpo.bolao_id ||
      (corpo.base !== "provisoria" && corpo.base !== "final")
    ) {
      return jsonResposta({ codigo: "campo_invalido" }, 400);
    }

    try {
      const resultado = await deps.processarPedido({
        bolao_id: corpo.bolao_id,
        base: corpo.base,
      });
      return jsonResposta(resultado, 200);
    } catch (erro) {
      if (erro instanceof ErroServico && CODIGOS_CONFLITO.has(erro.codigo)) {
        return jsonResposta({ codigo: erro.codigo }, 409);
      }
      return jsonResposta({ codigo: "erro_interno" }, 500);
    }
  };
}
