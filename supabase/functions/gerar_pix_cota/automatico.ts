// F16.5: ramo automático da Edge gerar_pix_cota (beta, D-07). Cria a cobrança Pix na conta
// AbacatePay do organizador, com o valor e a validade da reserva. Antes de criar, procura pela
// referência (id do pagamento): uma resposta perdida por timeout não gera segunda cobrança.
import {
  type ClienteAbacatePay,
  type CobrancaPix,
  ErroAbacatePay,
  VALIDADE_MINIMA_S,
} from "../_shared/infra/abacatepay.ts";

export type ContextoCobranca = {
  modo: "simples" | "automatico";
  noBeta: boolean;
  conexaoId: string | null;
  conexaoStatus: string | null;
  cobrancaRef: string | null;
  valorCt: number;
  expiraEm: string;
  nomeRecebedor: string;
  estado: string;
};

export interface PortaCobranca {
  contexto(pagamentoId: string): Promise<ContextoCobranca | null>;
  lerSegredos(conexaoId: string): Promise<{ chave: string; webhookSegredo: string } | null>;
  registrarCobranca(
    pagamentoId: string,
    cobrancaRef: string,
    contaRef: string,
    expiraEm: string,
    taxaCt: number,
  ): Promise<void>;
}

export type DepsCobranca = {
  porta: PortaCobranca;
  clienteAbacatePay(chave: string): ClienteAbacatePay;
  agora(): Date;
};

export type CodigoErroCobranca =
  | "recurso_desligado"
  | "conexao_inativa"
  | "abacatepay_indisponivel"
  | "reserva_quase_vencida"
  | "cobranca_divergente";

export class ErroCobranca extends Error {
  constructor(readonly codigo: CodigoErroCobranca) {
    super(codigo);
    this.name = "ErroCobranca";
  }
}

export type CobrancaGerada = {
  brCode: string;
  brCodeBase64: string;
  expiraEm: string;
  recebedor: string;
  aviso: string;
};

/** D-13.28: o app não afirma o nome do recebedor do provedor; pede conferência no banco. */
export const AVISO_RECEBEDOR =
  "Confira no seu banco se o nome do recebedor é este antes de confirmar";

const reutilizavel = (c: CobrancaPix) => c.status === "PENDING" || c.status === "PAID";

/** Devolve null quando o pagamento é do modo simples (o fluxo da F06 segue sem mudança). */
export async function gerarCobrancaAutomatica(
  pagamentoId: string,
  deps: DepsCobranca,
): Promise<CobrancaGerada | null> {
  const ctx = await deps.porta.contexto(pagamentoId);
  if (!ctx || ctx.modo !== "automatico") return null;
  if (!ctx.noBeta) throw new ErroCobranca("recurso_desligado");
  if (ctx.conexaoStatus !== "ativa" || !ctx.conexaoId) throw new ErroCobranca("conexao_inativa");
  const segredos = await deps.porta.lerSegredos(ctx.conexaoId);
  if (!segredos) throw new ErroCobranca("conexao_inativa");
  const ap = deps.clienteAbacatePay(segredos.chave);

  try {
    let c: CobrancaPix | undefined;
    if (ctx.cobrancaRef) {
      c = await ap.consultarCobranca(ctx.cobrancaRef);
      c = reutilizavel(c) ? c : undefined;
    }
    if (!c) {
      c = (await ap.listarCobrancas({ referencia: pagamentoId })).find(reutilizavel);
    }
    if (!c) {
      const segundos = Math.floor((Date.parse(ctx.expiraEm) - deps.agora().getTime()) / 1000);
      if (!(segundos >= VALIDADE_MINIMA_S)) throw new ErroCobranca("reserva_quase_vencida");
      c = await ap.criarCobrancaPix({
        valorCt: ctx.valorCt,
        descricao: "Cota Certa: cotas do bolão",
        expiraEmSegundos: segundos,
        referencia: pagamentoId,
      });
    }
    if (c.valorCt !== ctx.valorCt) throw new ErroCobranca("cobranca_divergente");
    if (c.id !== ctx.cobrancaRef) {
      await deps.porta.registrarCobranca(pagamentoId, c.id, ctx.conexaoId, c.expiraEm, c.taxaCt);
    }
    return {
      brCode: c.brCode,
      brCodeBase64: c.brCodeBase64,
      expiraEm: c.expiraEm || ctx.expiraEm,
      recebedor: ctx.nomeRecebedor,
      aviso: AVISO_RECEBEDOR,
    };
  } catch (e) {
    if (e instanceof ErroAbacatePay) throw new ErroCobranca("abacatepay_indisponivel");
    throw e;
  }
}
