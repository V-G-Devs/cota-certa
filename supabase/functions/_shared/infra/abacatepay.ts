// Cliente da API v2 do AbacatePay (https://docs.abacatepay.com, consultada em 2026-12-07;
// resumo em docs/pesquisa/abacatepay-v2.md). Só o necessário para a cobrança Pix das cotas (F16).
// A chave do organizador nunca entra em mensagem de erro nem em log.

export type StatusCobranca =
  | "PENDING"
  | "EXPIRED"
  | "CANCELLED"
  | "PAID"
  | "UNDER_DISPUTE"
  | "REFUNDED"
  | "REDEEMED"
  | "APPROVED"
  | "FAILED";

export type CobrancaPix = {
  id: string;
  valorCt: number;
  status: StatusCobranca;
  brCode: string;
  brCodeBase64: string;
  expiraEm: string;
  taxaCt: number;
  /** id local do `pagamento` (externalId na API). */
  referencia: string | null;
  devMode: boolean;
};

export type NovaCobranca = {
  valorCt: number;
  descricao: string;
  expiraEmSegundos: number;
  referencia: string;
};

export interface ClienteAbacatePay {
  criarCobrancaPix(e: NovaCobranca): Promise<CobrancaPix>;
  /** Objeto completo (com valor), pela listagem filtrada por id. */
  consultarCobranca(id: string): Promise<CobrancaPix>;
  listarCobrancas(filtro: { referencia: string }): Promise<CobrancaPix[]>;
  criarWebhook(
    e: { nome: string; endpoint: string; segredo: string; eventos: string[] },
  ): Promise<{ id: string }>;
  removerWebhook(id: string): Promise<void>;
}

export type CodigoErroAbacatePay =
  | "indisponivel"
  | "nao_autorizado"
  | "sem_permissao"
  | "invalido"
  | "nao_encontrada";

export class ErroAbacatePay extends Error {
  constructor(readonly codigo: CodigoErroAbacatePay, readonly status: number) {
    super(`abacatepay_${codigo} (HTTP ${status})`);
    this.name = "ErroAbacatePay";
  }
}

/** Limites da API v2 (pages/transparents/create). */
export const VALOR_MINIMO_CT = 100;
export const VALIDADE_MINIMA_S = 300;
const TEMPO_LIMITE_MS = 10_000;
// Teto da integração de cotas para rejeitar valores implausíveis em centavos.
const VALOR_MAXIMO_CT = 100_000_000;

type CobrancaApi = {
  id: string;
  amount: number;
  status: StatusCobranca;
  brCode?: string;
  brCodeBase64?: string;
  expiresAt?: string;
  platformFee?: number | null;
  externalId?: string | null;
  metadata?: Record<string, unknown> | null;
  devMode?: boolean;
};

function centavosValidos(valor: unknown): valor is number {
  return typeof valor === "number" && Number.isSafeInteger(valor) && valor >= 0 &&
    valor <= VALOR_MAXIMO_CT;
}

function paraCobranca(c: CobrancaApi | null | undefined): CobrancaPix {
  if (!c || !centavosValidos(c.amount) || !centavosValidos(c.platformFee ?? 0)) {
    throw new ErroAbacatePay("invalido", 200);
  }
  const ref = c.externalId ?? c.metadata?.referencia;
  return {
    id: c.id,
    valorCt: c.amount,
    status: c.status,
    brCode: c.brCode ?? "",
    brCodeBase64: c.brCodeBase64 ?? "",
    expiraEm: c.expiresAt ?? "",
    taxaCt: c.platformFee ?? 0,
    referencia: typeof ref === "string" ? ref : null,
    devMode: c.devMode ?? false,
  };
}

function codigoDoErro(status: number, mensagem: string): CodigoErroAbacatePay {
  if (status === 0 || status === 429 || status >= 500) return "indisponivel";
  if (status === 401 || status === 403) {
    return /insufficient permissions/i.test(mensagem) ? "sem_permissao" : "nao_autorizado";
  }
  if (/not found/i.test(mensagem)) return "nao_encontrada";
  return "invalido";
}

export function criarClienteAbacatePay(
  chave: string,
  base = "https://api.abacatepay.com/v2",
  f: typeof fetch = fetch,
): ClienteAbacatePay {
  async function chamar<T>(metodo: "GET" | "POST", caminho: string, corpo?: unknown): Promise<T> {
    let resp: Response;
    try {
      resp = await f(`${base}${caminho}`, {
        method: metodo,
        headers: {
          authorization: `Bearer ${chave}`,
          ...(corpo === undefined ? {} : { "content-type": "application/json" }),
        },
        body: corpo === undefined ? undefined : JSON.stringify(corpo),
        signal: AbortSignal.timeout(TEMPO_LIMITE_MS),
      });
    } catch {
      throw new ErroAbacatePay("indisponivel", 0);
    }
    let json: { data?: unknown; success?: boolean; error?: unknown } = {};
    try {
      json = (await resp.json()) ?? {};
    } catch {
      // corpo vazio ou não JSON: decide pelo status
    }
    if (!resp.ok || json.success === false) {
      const msg = typeof json.error === "string" ? json.error : "";
      throw new ErroAbacatePay(codigoDoErro(resp.ok ? 400 : resp.status, msg), resp.status);
    }
    return json.data as T;
  }

  async function listarPor(filtro: "id" | "externalId", valor: string): Promise<CobrancaPix[]> {
    const lista = await chamar<CobrancaApi[]>(
      "GET",
      `/transparents/list?${filtro}=${encodeURIComponent(valor)}`,
    );
    if (!Array.isArray(lista)) throw new ErroAbacatePay("invalido", 200);
    return lista.map(paraCobranca);
  }

  return {
    async criarCobrancaPix(e) {
      if (!centavosValidos(e.valorCt) || e.valorCt < VALOR_MINIMO_CT) {
        throw new ErroAbacatePay("invalido", 0);
      }
      if (!Number.isSafeInteger(e.expiraEmSegundos) || e.expiraEmSegundos < VALIDADE_MINIMA_S) {
        throw new ErroAbacatePay("invalido", 0);
      }
      const c = await chamar<CobrancaApi>("POST", "/transparents/create", {
        method: "PIX",
        data: {
          amount: e.valorCt,
          description: e.descricao.slice(0, 500),
          expiresIn: e.expiraEmSegundos,
          externalId: e.referencia,
          metadata: { referencia: e.referencia },
        },
      });
      return paraCobranca(c);
    },
    async consultarCobranca(id) {
      const c = (await listarPor("id", id)).find((x) => x.id === id);
      if (!c) throw new ErroAbacatePay("nao_encontrada", 200);
      return c;
    },
    listarCobrancas: ({ referencia }) => listarPor("externalId", referencia),
    async criarWebhook(e) {
      const w = await chamar<{ id: string }>("POST", "/webhooks/create", {
        name: e.nome,
        endpoint: e.endpoint,
        secret: e.segredo,
        events: e.eventos,
      });
      return { id: w.id };
    },
    async removerWebhook(id) {
      await chamar<unknown>("POST", `/webhooks/delete?id=${encodeURIComponent(id)}`);
    },
  };
}
