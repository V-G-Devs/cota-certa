// Lógica pura e handler HTTP da Edge `processar_rateio` (F12.3).
// Usa `estimarRateio` e `ratearLiquido` do domínio F01 e grava no banco via `interno.calcular_rateio`.
import { type CotaRateio, estimarRateio, ratearLiquido } from "../_shared/dominio/rateio.ts";
import { ErroDominio } from "../_shared/dominio/erros.ts";

export type BaseFaixa = "bruto" | "liquido";

export type FaixaResultado = {
  ganhadores?: number;
  valor_ct: number | null;
  base: BaseFaixa;
};

export type Faixas = Partial<Record<"sena" | "quina" | "quadra", FaixaResultado>>;

export type Contagens = {
  sena: number;
  quina: number;
  quadra: number;
};

export type CotaEntrada = {
  cota_id: string;
  numero: number;
  peso: number;
  titular_id: string;
};

export type EntradaRateio = {
  bolao_id: string;
  resultado_id: string;
  fechamento_id: string;
  aliquota_ir_bp: number;
  faixas: Faixas;
  contagens: Contagens;
  cotas: CotaEntrada[];
};

export type ParcelaRpc = {
  cota_id: string;
  valor_ct: number;
  ordem_resto: number;
};

export type CalculoRpc = {
  bruto_ct: number | null;
  ir_ct: number | null;
  liquido_est_ct: number | null;
  recebido_ct: number | null;
  justificativa: string | null;
  comprovante_id: string | null;
  estimativa_incompleta: boolean;
  parcelas: ParcelaRpc[];
};

export type RpcRateio = (
  nome: "ler_entrada_rateio" | "calcular_rateio",
  params: Record<string, unknown>,
) => Promise<unknown>;

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function brutoDasFaixas(
  faixas: Faixas,
  contagens: Contagens,
): { brutoCt: number | null; base: BaseFaixa; incompleta: boolean } {
  const chaves = ["sena", "quina", "quadra"] as const;
  let total = 0n;
  let tevePremiada = false;
  let todasLiquidas = true;

  for (const chave of chaves) {
    const qtd = contagens[chave] ?? 0;
    if (qtd <= 0) continue;
    tevePremiada = true;
    const f = faixas[chave];
    if (!f || f.valor_ct === null || f.valor_ct === undefined) {
      return { brutoCt: null, base: "bruto", incompleta: true };
    }
    if (!Number.isSafeInteger(f.valor_ct) || f.valor_ct < 0) {
      return { brutoCt: null, base: "bruto", incompleta: true };
    }
    total += BigInt(qtd) * BigInt(f.valor_ct);
    if (f.base !== "liquido") {
      todasLiquidas = false;
    }
  }

  if (!tevePremiada) {
    return { brutoCt: 0, base: "bruto", incompleta: false };
  }

  return {
    brutoCt: total <= BigInt(Number.MAX_SAFE_INTEGER) ? Number(total) : null,
    base: todasLiquidas ? "liquido" : "bruto",
    incompleta: total > BigInt(Number.MAX_SAFE_INTEGER),
  };
}

/** Soma das faixas premiadas cuja fonte publica o valor bruto (chamada só com faixas completas). */
function brutoTributavel(faixas: Faixas, contagens: Contagens): number {
  let total = 0n;
  for (const chave of ["sena", "quina", "quadra"] as const) {
    const qtd = contagens[chave] ?? 0;
    const f = faixas[chave];
    if (qtd > 0 && f && f.base !== "liquido" && f.valor_ct !== null) {
      total += BigInt(qtd) * BigInt(f.valor_ct);
    }
  }
  return Number(total);
}

function mapearCotas(entrada: EntradaRateio): {
  cotasDominio: CotaRateio[];
  idPorNumero: Map<number, string>;
} {
  const idPorNumero = new Map<number, string>();
  const cotasDominio: CotaRateio[] = entrada.cotas.map((c) => {
    idPorNumero.set(c.numero, c.cota_id);
    return {
      numero: c.numero,
      peso: c.peso,
      titularId: c.titular_id,
    };
  });
  return { cotasDominio, idPorNumero };
}

export function montarEstimativa(entrada: EntradaRateio): CalculoRpc {
  const { brutoCt, incompleta } = brutoDasFaixas(entrada.faixas, entrada.contagens);
  if (incompleta || brutoCt === null) {
    return {
      bruto_ct: null,
      ir_ct: null,
      liquido_est_ct: null,
      recebido_ct: null,
      justificativa: null,
      comprovante_id: null,
      estimativa_incompleta: true,
      parcelas: [],
    };
  }

  const { cotasDominio, idPorNumero } = mapearCotas(entrada);
  // A alíquota incide só sobre as faixas publicadas como bruto; faixa já líquida não paga IR de novo.
  const tributavelCt = brutoTributavel(entrada.faixas, entrada.contagens);
  const irCt = estimarRateio(tributavelCt, entrada.aliquota_ir_bp, cotasDominio).irCt!;
  const calc = ratearLiquido(brutoCt - irCt, cotasDominio);

  return {
    bruto_ct: brutoCt,
    ir_ct: irCt,
    liquido_est_ct: calc.liquidoCt,
    recebido_ct: null,
    justificativa: null,
    comprovante_id: null,
    estimativa_incompleta: false,
    parcelas: calc.parcelas.map((p) => ({
      cota_id: idPorNumero.get(p.numero)!,
      valor_ct: p.valorCt,
      ordem_resto: p.ordemResto,
    })),
  };
}

export function montarFinal(
  entrada: EntradaRateio,
  recebidoCt: number,
  comprovanteId: string,
  justificativa: string | null,
  liquidoEstCt: number | null,
): CalculoRpc {
  const { cotasDominio, idPorNumero } = mapearCotas(entrada);
  const calc = ratearLiquido(recebidoCt, cotasDominio);
  return {
    bruto_ct: null,
    ir_ct: null,
    liquido_est_ct: liquidoEstCt,
    recebido_ct: recebidoCt,
    justificativa,
    comprovante_id: comprovanteId,
    estimativa_incompleta: false,
    parcelas: calc.parcelas.map((p) => ({
      cota_id: idPorNumero.get(p.numero)!,
      valor_ct: p.valorCt,
      ordem_resto: p.ordemResto,
    })),
  };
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

function extrairCodigoPg(erro: unknown): string | null {
  if (erro && typeof erro === "object" && "code" in erro && erro.code === "P0001") {
    const msg = "message" in erro && typeof erro.message === "string"
      ? erro.message
      : "erro_inesperado";
    return msg;
  }
  if (erro instanceof ErroDominio) {
    return erro.codigo;
  }
  return null;
}

export type DepsHandlerRateio = {
  tokenTarefas: string;
  resolverAtor(jwt: string): Promise<string | null>;
  rpc: RpcRateio;
};

type CorpoRequisicao = {
  bolao_id?: unknown;
  modo?: unknown;
  recebido_ct?: unknown;
  comprovante_id?: unknown;
  justificativa?: unknown;
};

export function criarHandler(
  deps: DepsHandlerRateio,
): (req: Request) => Promise<Response> {
  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") {
      return new Response("ok", { status: 200, headers: CORS });
    }
    if (req.method !== "POST") {
      return jsonResposta(405, { codigo: "metodo_nao_permitido" });
    }

    let corpo: CorpoRequisicao;
    try {
      corpo = await req.json();
    } catch {
      return jsonResposta(400, { codigo: "corpo_invalido" });
    }

    if (
      typeof corpo?.bolao_id !== "string" ||
      !UUID_RE.test(corpo.bolao_id) ||
      (corpo.modo !== "estimativa" && corpo.modo !== "liquido")
    ) {
      return jsonResposta(400, { codigo: "campo_invalido" });
    }

    const auth = req.headers.get("authorization") ?? "";
    const bearer = auth.startsWith("Bearer ") ? auth.slice(7) : "";

    let atorId: string | null = null;
    if (corpo.modo === "estimativa") {
      if (!deps.tokenTarefas || !bearer || !tokenIgual(bearer, deps.tokenTarefas)) {
        return jsonResposta(401, { codigo: "nao_autorizado" });
      }
    } else {
      if (!bearer) {
        return jsonResposta(401, { codigo: "nao_autenticado" });
      }
      atorId = await deps.resolverAtor(bearer);
      if (!atorId) {
        return jsonResposta(401, { codigo: "nao_autenticado" });
      }
      if (
        typeof corpo.recebido_ct !== "number" ||
        !Number.isSafeInteger(corpo.recebido_ct) ||
        corpo.recebido_ct < 0 ||
        typeof corpo.comprovante_id !== "string" ||
        !UUID_RE.test(corpo.comprovante_id) ||
        (corpo.justificativa !== undefined &&
          corpo.justificativa !== null &&
          typeof corpo.justificativa !== "string")
      ) {
        return jsonResposta(400, { codigo: "campo_invalido" });
      }
    }

    try {
      const entrada = (await deps.rpc("ler_entrada_rateio", {
        p_bolao_id: corpo.bolao_id,
      })) as EntradaRateio;

      if (entrada.cotas.length === 0) {
        return jsonResposta(409, { codigo: "sem_cotas_elegiveis" });
      }

      let metodo: "estimativa" | "liquido_informado";
      let calculo: CalculoRpc;

      if (corpo.modo === "estimativa") {
        metodo = "estimativa";
        calculo = montarEstimativa(entrada);
      } else {
        metodo = "liquido_informado";
        const estimativa = montarEstimativa(entrada);
        calculo = montarFinal(
          entrada,
          corpo.recebido_ct as number,
          corpo.comprovante_id as string,
          (corpo.justificativa as string | null | undefined) ?? null,
          estimativa.liquido_est_ct,
        );
        calculo.bruto_ct = estimativa.bruto_ct;
        calculo.ir_ct = estimativa.ir_ct;
      }

      const rateio = await deps.rpc("calcular_rateio", {
        p_bolao_id: entrada.bolao_id,
        p_resultado_id: entrada.resultado_id,
        p_metodo: metodo,
        p_calculo: calculo,
        p_ator_id: atorId,
      });

      return jsonResposta(200, { rateio });
    } catch (erro) {
      const codigo = extrairCodigoPg(erro);
      if (codigo) {
        return jsonResposta(409, { codigo });
      }
      return jsonResposta(500, { codigo: "erro_inesperado" });
    }
  };
}
