// F16.9: reconciliação das cobranças do modo automático (beta), chamada a cada 2 min pelo pg_cron
// (`interno.disparar_reconciliacao`) com TOKEN_SERVICO. Retoma entradas de webhook paradas, consulta
// cobranças abertas (webhook perdido), registra cobranças criadas cuja resposta se perdeu e remove o
// webhook de conexões desconectadas. Provedor fora do ar interrompe o lote: nada é marcado como pago.
import { type CobrancaPix, ErroAbacatePay } from "../_shared/infra/abacatepay.ts";
import { iguaisTempoConstante } from "../_shared/infra/webhook_abacatepay.ts";
import {
  type ConexaoWebhook,
  type DepsProcessar,
  type PortaWebhook,
  processarEntrada,
} from "../webhook_cota/processar.ts";

export interface PortaReconciliar extends PortaWebhook {
  entradasParaReprocessar(limite: number): Promise<{ id: string; reivindicacao: string }[]>;
  cobrancasParaReconciliar(limite: number): Promise<{
    pagamentoId: string;
    cobrancaRef: string;
    conexaoId: string;
    entradaRecebidaEm: string | null;
  }[]>;
  pagamentosSemCobranca(): Promise<{ pagamentoId: string; conexaoId: string }[]>;
  registrarCobranca(
    pagamentoId: string,
    cobrancaRef: string,
    contaRef: string,
    expiraEm: string,
    taxaCt: number,
  ): Promise<void>;
  conexoesParaLimpar(): Promise<{ id: string; webhookRef: string | null }[]>;
  apagarSegredos(conexaoId: string): Promise<void>;
}

export type DepsReconciliar = DepsProcessar & { porta: PortaReconciliar; agora(): Date };

export type ResultadoReconciliacao = {
  entradas: number;
  cobrancas: number;
  confirmadas: number;
  erros: number;
  adiado?: true;
};

const LIMITE_ENTRADAS = 50;
const LIMITE_COBRANCAS = 100;

const indisponivel = (e: unknown) => e instanceof ErroAbacatePay && e.codigo === "indisponivel";
const reutilizavel = (c: CobrancaPix) => c.status === "PENDING" || c.status === "PAID";

export async function reconciliar(deps: DepsReconciliar): Promise<ResultadoReconciliacao> {
  const r: ResultadoReconciliacao = { entradas: 0, cobrancas: 0, confirmadas: 0, erros: 0 };
  const conexoes = new Map<string, ConexaoWebhook | null>();
  const conexao = async (id: string) => {
    if (!conexoes.has(id)) conexoes.set(id, await deps.porta.conexaoWebhook(id));
    return conexoes.get(id)!;
  };
  const cliente = async (id: string) => {
    const c = await conexao(id);
    return c ? deps.clienteAbacatePay(c.chave) : null;
  };

  try {
    for (const { id, reivindicacao } of await deps.porta.entradasParaReprocessar(LIMITE_ENTRADAS)) {
      r.entradas++;
      try {
        if ((await processarEntrada(id, deps, reivindicacao)) === "erro") r.erros++;
      } catch (e) {
        if (indisponivel(e)) throw e;
        // Uma falha inesperada deixa a entrada disponível após o vencimento da reivindicação.
        r.erros++;
        console.error(JSON.stringify({
          fn: "reconciliar_cobrancas",
          entrada_id: id,
          erro: "falha_ao_reprocessar_entrada",
        }));
      }
    }

    for (const c of await deps.porta.cobrancasParaReconciliar(LIMITE_COBRANCAS)) {
      const ap = await cliente(c.conexaoId);
      if (!ap) {
        r.erros++;
        continue;
      }
      let cob: CobrancaPix;
      try {
        cob = await ap.consultarCobranca(c.cobrancaRef);
      } catch (e) {
        if (indisponivel(e)) throw e;
        r.erros++;
        continue;
      }
      r.cobrancas++;
      if (cob.status !== "PAID") continue;
      const pagoEm = c.entradaRecebidaEm ?? deps.agora().toISOString();
      const res = await deps.porta.aplicarPagamento(cob.id, cob.valorCt, cob.taxaCt, pagoEm, null);
      if (res === "confirmado") r.confirmadas++;
    }

    for (const p of await deps.porta.pagamentosSemCobranca()) {
      const ap = await cliente(p.conexaoId);
      if (!ap) continue;
      try {
        const cob = (await ap.listarCobrancas({ referencia: p.pagamentoId })).find(reutilizavel);
        if (cob) {
          await deps.porta.registrarCobranca(
            p.pagamentoId,
            cob.id,
            p.conexaoId,
            cob.expiraEm,
            cob.taxaCt,
          );
        }
      } catch (e) {
        if (indisponivel(e)) throw e;
        r.erros++;
      }
    }

    for (const k of await deps.porta.conexoesParaLimpar()) {
      const ap = await cliente(k.id);
      if (ap && k.webhookRef) {
        try {
          await ap.removerWebhook(k.webhookRef);
        } catch (e) {
          if (indisponivel(e)) throw e;
          if (!(e instanceof ErroAbacatePay && e.codigo === "nao_encontrada")) {
            r.erros++;
            continue; // sem remover o webhook, os segredos ficam para a próxima rodada
          }
        }
      }
      await deps.porta.apagarSegredos(k.id);
    }
  } catch (e) {
    if (indisponivel(e)) return { ...r, adiado: true };
    throw e;
  }
  return r;
}

const json = (status: number, corpo: unknown) =>
  new Response(JSON.stringify(corpo), { status, headers: { "content-type": "application/json" } });

export function criarHandler(deps: DepsReconciliar & { tokenServico: string }) {
  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") return json(405, { codigo: "metodo_nao_permitido" });
    const auth = req.headers.get("authorization") ?? "";
    const recebido = auth.startsWith("Bearer ") ? auth.slice(7) : "";
    if (!deps.tokenServico || !recebido || !iguaisTempoConstante(recebido, deps.tokenServico)) {
      return json(401, { codigo: "nao_autorizado" });
    }
    const r = await reconciliar(deps);
    console.log(JSON.stringify({ fn: "reconciliar_cobrancas", ...r }));
    return json(200, r);
  };
}
