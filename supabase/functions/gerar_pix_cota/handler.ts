import { montarBrCode } from "../_shared/dominio/pix_brcode.ts";
import { type CobrancaGerada, ErroCobranca } from "./automatico.ts";

export type DependenciasPixCota = {
  verificarJwt(jwt: string): Promise<string | null>;
  chamarRpc(nome: string, params: Record<string, unknown>): Promise<unknown>;
  /** F16.5 (beta): cobrança na conta AbacatePay do organizador; null = modo simples. */
  cobrancaAutomatica?(pagamentoId: string): Promise<CobrancaGerada | null>;
};

function statusErroCobranca(codigo: string): number {
  if (codigo === "recurso_desligado") return 403;
  if (codigo === "abacatepay_indisponivel") return 503;
  return 409;
}

export const CORS: Record<string, string> = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, x-client-info, apikey, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
};

function respostaJson(status: number, corpo: unknown): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { ...CORS, "content-type": "application/json" },
  });
}

type DadosPrepararPagamento = {
  pagamento_id: string;
  txid: string;
  valor_ct: number;
  chave: string;
  nome_recebedor: string;
  mascara_chave: string;
  expira_em: string;
  estado: string;
  /** F16.5: só "automatico" abre a conexão direta para a cobrança do AbacatePay. */
  modo_pix?: string;
  aviso_chave_pendente: {
    versao_id: string;
    mascara_anterior: string | null;
    mascara_nova: string;
    alterada_em: string;
  } | null;
};

function statusDoCodigo(codigo: string): number {
  if (codigo === "sem_permissao") return 403;
  if (codigo === "reserva_inexistente") return 404;
  return 409;
}

function extrairErroRpc(err: unknown): { code?: string; message?: string } | null {
  if (err && typeof err === "object") {
    const o = err as { code?: unknown; message?: unknown };
    return {
      code: typeof o.code === "string" ? o.code : undefined,
      message: typeof o.message === "string" ? o.message : undefined,
    };
  }
  return null;
}

/**
 * Handler da Edge `gerar_pix_cota`.
 * Valida o JWT, chama `servico_preparar_pagamento` e monta o BR Code estático (EMV/BCB).
 * A chave Pix em claro nunca sai fora do `br_code` e nunca vai para log.
 */
export function criarHandler(dep: DependenciasPixCota): (req: Request) => Promise<Response> {
  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") {
      return new Response("ok", { status: 200, headers: CORS });
    }
    if (req.method !== "POST") {
      return respostaJson(405, { codigo: "metodo_invalido" });
    }

    const auth = req.headers.get("authorization");
    if (!auth?.startsWith("Bearer ")) {
      return respostaJson(401, { codigo: "nao_autenticado" });
    }
    const authId = await dep.verificarJwt(auth.slice(7));
    if (!authId) {
      return respostaJson(401, { codigo: "nao_autenticado" });
    }

    let corpo: { reserva_id?: unknown; chave_repeticao?: unknown };
    try {
      corpo = await req.json();
    } catch {
      return respostaJson(400, { codigo: "campo_invalido" });
    }
    if (typeof corpo?.reserva_id !== "string" || corpo.reserva_id.trim() === "") {
      return respostaJson(400, { codigo: "campo_invalido" });
    }
    const chaveRepeticao = typeof corpo.chave_repeticao === "string" ? corpo.chave_repeticao : null;

    let dados: DadosPrepararPagamento;
    try {
      dados = (await dep.chamarRpc("servico_preparar_pagamento", {
        p_reserva_id: corpo.reserva_id,
        p_auth_id: authId,
        p_chave_repeticao: chaveRepeticao,
      })) as DadosPrepararPagamento;
    } catch (err) {
      const info = extrairErroRpc(err);
      if (info?.code === "P0001" && info.message) {
        return respostaJson(statusDoCodigo(info.message), { codigo: info.message });
      }
      return respostaJson(500, { codigo: "erro_inesperado" });
    }

    if (dep.cobrancaAutomatica && dados.modo_pix === "automatico") {
      let auto: CobrancaGerada | null;
      try {
        auto = await dep.cobrancaAutomatica(dados.pagamento_id);
      } catch (err) {
        if (err instanceof ErroCobranca) {
          return respostaJson(statusErroCobranca(err.codigo), { codigo: err.codigo });
        }
        return respostaJson(500, { codigo: "erro_inesperado" });
      }
      if (auto) {
        // Automático: o BR Code é o da cobrança do AbacatePay; a chave do organizador não aparece.
        return respostaJson(200, {
          modo: "automatico",
          pagamento_id: dados.pagamento_id,
          valor_ct: dados.valor_ct,
          br_code: auto.brCode,
          br_code_base64: auto.brCodeBase64,
          nome_recebedor: auto.recebedor,
          aviso_recebedor: auto.aviso,
          expira_em: auto.expiraEm,
          estado: dados.estado,
        });
      }
    }

    const brCode = montarBrCode({
      chave: dados.chave,
      nomeRecebedor: dados.nome_recebedor,
      cidade: "BRASIL",
      valorCt: Number(dados.valor_ct),
      txid: dados.txid,
    });

    return respostaJson(200, {
      modo: "simples",
      pagamento_id: dados.pagamento_id,
      txid: dados.txid,
      valor_ct: dados.valor_ct,
      br_code: brCode,
      nome_recebedor: dados.nome_recebedor,
      mascara_chave: dados.mascara_chave,
      expira_em: dados.expira_em,
      estado: dados.estado,
      aviso_chave_pendente: dados.aviso_chave_pendente ?? null,
    });
  };
}
