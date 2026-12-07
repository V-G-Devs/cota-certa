// F16.7: processamento de uma entrada de webhook já persistida. Nunca confirma só pelo evento:
// reconsulta a cobrança no AbacatePay e passa ao banco o valor e o status vistos lá. Usado pela
// própria webhook_cota (depois do 200) e pela reconciliar_cobrancas (F16.9).
import { type ClienteAbacatePay, ErroAbacatePay } from "../_shared/infra/abacatepay.ts";
import { pixTestePago, referenciaTeste } from "../_shared/infra/conexao_abacatepay.ts";

export type Entrada = {
  id: string;
  contaRef: string;
  eventoRef: string;
  tipo: string;
  cobrancaRef: string | null;
  estado: string;
  recebidaEm: string;
};

export type ConexaoWebhook = {
  ambiente: "dev" | "producao";
  chave: string;
  webhookSegredo: string;
};

export interface PortaWebhook {
  conexaoWebhook(conexaoId: string): Promise<ConexaoWebhook | null>;
  registrarEntrada(e: {
    ambiente: "dev" | "producao";
    contaRef: string;
    eventoRef: string;
    digest: Uint8Array;
    tipo: string;
    cobrancaRef: string | null;
    payloadMin: unknown;
  }): Promise<{ id: string; nova: boolean; estado: string }>;
  lerEntrada(id: string, reivindicacao?: string): Promise<Entrada | null>;
  marcarEntrada(
    id: string,
    estado: "processada" | "erro" | "ignorada",
    erro?: string,
    reivindicacao?: string,
  ): Promise<void>;
  ativarConexao(conexaoId: string): Promise<void>;
  aplicarPagamento(
    cobrancaRef: string,
    valorCt: number,
    taxaCt: number,
    pagoEm: string,
    entradaId: string | null,
  ): Promise<string>;
}

export type DepsProcessar = {
  porta: PortaWebhook;
  clienteAbacatePay(chave: string): ClienteAbacatePay;
};

export const EVENTO_PAGO = "transparent.completed";

function log(e: Entrada, estado: string) {
  console.log(
    JSON.stringify({ fn: "webhook_cota", conexao: e.contaRef, evento_ref: e.eventoRef, estado }),
  );
}

export async function processarEntrada(
  entradaId: string,
  deps: DepsProcessar,
  reivindicacao?: string,
): Promise<"processada" | "erro" | "ignorada"> {
  const e = await deps.porta.lerEntrada(entradaId, reivindicacao);
  if (!e || e.estado === "processada" || e.estado === "ignorada" || e.estado === "quarentena") {
    return "ignorada";
  }
  const falhar = async (motivo: string) => {
    await deps.porta.marcarEntrada(e.id, "erro", motivo, reivindicacao);
    log(e, `erro:${motivo}`);
    return "erro" as const;
  };
  if (e.tipo !== EVENTO_PAGO || !e.cobrancaRef) {
    await deps.porta.marcarEntrada(e.id, "ignorada", undefined, reivindicacao);
    log(e, "ignorada");
    return "ignorada";
  }
  const con = await deps.porta.conexaoWebhook(e.contaRef);
  if (!con) return await falhar("conexao_sem_segredo");

  let c;
  try {
    c = await deps.clienteAbacatePay(con.chave).consultarCobranca(e.cobrancaRef);
  } catch (erro) {
    if (erro instanceof ErroAbacatePay) {
      // A rodada do cron adia o lote; a reivindicação expira sem consumir uma tentativa.
      if (reivindicacao && erro.codigo === "indisponivel") throw erro;
      return await falhar(`abacatepay_${erro.codigo}`);
    }
    throw erro;
  }
  if (c.status !== "PAID") return await falhar("nao_pago_na_reconsulta");

  if (c.referencia === referenciaTeste(e.contaRef)) {
    if (!pixTestePago(c, e.contaRef)) return await falhar("pix_teste_valor_divergente");
    await deps.porta.ativarConexao(e.contaRef);
  } else {
    const r = await deps.porta.aplicarPagamento(c.id, c.valorCt, c.taxaCt, e.recebidaEm, e.id);
    // Webhook antes do registro da cobrança (resposta lenta): a reconciliação tenta de novo.
    if (r === "cobranca_desconhecida") return await falhar(r);
  }
  await deps.porta.marcarEntrada(e.id, "processada", undefined, reivindicacao);
  log(e, "processada");
  return "processada";
}
