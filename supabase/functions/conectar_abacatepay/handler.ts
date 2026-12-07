// Edge `conectar_abacatepay` (F16.4): liga a conta AbacatePay do organizador (beta, D-07).
// POST {chave, declaro_sem_saque, taxa_politica} → guarda no Vault, cadastra o webhook com o segredo
// na URL e cria o Pix de teste que o próprio organizador paga para a própria conta (D-14.1).
// POST {verificar: true} → ativa a conexão quando o Pix de teste consta pago.
// A chave nunca volta ao cliente e nunca vai para log.
import { type ClienteAbacatePay, ErroAbacatePay } from "../_shared/infra/abacatepay.ts";
import {
  ambienteDaChave,
  ErroRegra,
  limparConexao,
  logFalhaLimpeza,
  paraResponse,
  type PortaConexao,
  referenciaTeste,
  type Resposta,
} from "../_shared/infra/conexao_abacatepay.ts";

/** D-14.1 previa R$ 0,01; o mínimo da API v2 é 100 centavos (docs/pesquisa/abacatepay-v2.md). */
export const VALOR_PIX_TESTE_CT = 100;
const VALIDADE_PIX_TESTE_S = 30 * 60;

export type DepsConectar = {
  porta: PortaConexao;
  clienteAbacatePay(chave: string): ClienteAbacatePay;
  /** URL pública da Edge webhook_cota (secret URL_WEBHOOK_COTA). */
  urlWebhook: string;
  gerarSegredo(): string;
  /** Só o local e o ensaio aceitam chave de sandbox (secret ABACATEPAY_PERMITE_DEV=1). Na produção
   * o secret não existe: uma conexão `dev` confirmaria cotas com Pix simulado (revisão F16, E1). */
  permiteDev: boolean;
};

const ok = (corpo: unknown): Resposta => ({ status: 200, corpo });
const erro = (status: number, codigo: string): Resposta => ({ status, corpo: { codigo } });

async function verificar(perfilId: string, deps: DepsConectar): Promise<Resposta> {
  const c = await deps.porta.conexaoAberta(perfilId);
  if (!c) return erro(404, "conexao_ausente");
  if (c.status === "ativa") return ok({ status: "ativa" });
  const segredos = await deps.porta.lerSegredos(c.id);
  if (!segredos) return erro(409, "conexao_inativa");
  try {
    const cobrancas = await deps.clienteAbacatePay(segredos.chave)
      .listarCobrancas({ referencia: referenciaTeste(c.id) });
    if (cobrancas.some((x) => x.status === "PAID" && x.valorCt === VALOR_PIX_TESTE_CT)) {
      await deps.porta.ativar(c.id, c.webhookRef);
      return ok({ status: "ativa" });
    }
    return ok({ status: "testando" });
  } catch (e) {
    if (e instanceof ErroAbacatePay) return erro(503, "abacatepay_indisponivel");
    throw e;
  }
}

export async function conectar(
  perfilId: string,
  entrada: Record<string, unknown>,
  deps: DepsConectar,
): Promise<Resposta> {
  if (!(await deps.porta.noBeta(perfilId))) return erro(403, "recurso_desligado");
  if (entrada.verificar === true) return await verificar(perfilId, deps);

  const { chave, declaro_sem_saque, taxa_politica } = entrada;
  if (declaro_sem_saque !== true) return erro(400, "declaracao_saque_obrigatoria");
  if (taxa_politica !== "organizador" && taxa_politica !== "orcamento") {
    return erro(400, "campo_invalido");
  }
  const ambiente = typeof chave === "string" ? ambienteDaChave(chave) : null;
  if (!ambiente || typeof chave !== "string") return erro(400, "chave_invalida");
  if (ambiente !== "producao" && !deps.permiteDev) return erro(400, "chave_de_teste_recusada");

  const segredo = deps.gerarSegredo();
  let conexaoId: string;
  try {
    conexaoId = await deps.porta.guardarConexao({
      perfilId,
      ambiente,
      chave,
      webhookSegredo: segredo,
      taxaPolitica: taxa_politica,
    });
  } catch (e) {
    if (e instanceof ErroRegra) {
      return erro(e.codigo === "recurso_desligado" ? 403 : 409, e.codigo);
    }
    return erro(500, "erro_inesperado");
  }

  const ap = deps.clienteAbacatePay(chave);
  let webhookId: string | null = null;
  const desfazer = async () => {
    try {
      const abertas = await deps.porta.desconectar(
        conexaoId,
        "falha_ao_conectar",
        webhookId ?? undefined,
      );
      if (abertas === 0) {
        await limparConexao(
          { id: conexaoId, webhookRef: webhookId },
          () => Promise.resolve(ap),
          deps.porta,
        );
      }
    } catch (e) {
      logFalhaLimpeza("conectar_abacatepay", e);
    }
  };
  try {
    const url = new URL(deps.urlWebhook);
    url.searchParams.set("conexao", conexaoId);
    url.searchParams.set("webhookSecret", segredo);
    const w = await ap.criarWebhook({
      nome: `Cota Certa ${conexaoId.slice(0, 8)}`,
      endpoint: url.toString(),
      segredo,
      eventos: ["transparent.completed"],
    }).catch((e) => {
      throw { etapa: "webhook", e };
    });
    webhookId = w.id;
    await deps.porta.definirWebhook(conexaoId, w.id);
    const teste = await ap.criarCobrancaPix({
      valorCt: VALOR_PIX_TESTE_CT,
      descricao: "Cota Certa: Pix de teste da sua conta",
      expiraEmSegundos: VALIDADE_PIX_TESTE_S,
      referencia: referenciaTeste(conexaoId),
    }).catch((e) => {
      throw { etapa: "cobranca", e };
    });
    return ok({
      status: "testando",
      cobranca_teste: {
        br_code: teste.brCode,
        br_code_base64: teste.brCodeBase64,
        valor_ct: teste.valorCt,
        expira_em: teste.expiraEm,
      },
    });
  } catch (falha) {
    await desfazer();
    const { etapa, e } = (falha ?? {}) as { etapa?: string; e?: unknown };
    if (e instanceof ErroAbacatePay) {
      if (e.codigo === "indisponivel") return erro(503, "abacatepay_indisponivel");
      if (e.codigo === "nao_autorizado") return erro(400, "chave_invalida");
      if (e.codigo === "sem_permissao") {
        return erro(
          400,
          etapa === "webhook" ? "permissao_webhook_faltando" : "permissao_cobranca_faltando",
        );
      }
      return erro(400, "abacatepay_recusou");
    }
    return erro(500, "erro_inesperado");
  }
}

export function criarHandler(
  deps: DepsConectar & { verificarJwt(jwt: string): Promise<string | null> },
): (req: Request) => Promise<Response> {
  return async (req) => {
    if (req.method === "OPTIONS") return paraResponse({ status: 200, corpo: "ok" });
    if (req.method !== "POST") return paraResponse(erro(405, "metodo_invalido"));
    const auth = req.headers.get("authorization");
    const authId = auth?.startsWith("Bearer ") ? await deps.verificarJwt(auth.slice(7)) : null;
    if (!authId) return paraResponse(erro(401, "nao_autenticado"));
    let entrada: unknown;
    try {
      entrada = await req.json();
    } catch {
      return paraResponse(erro(400, "campo_invalido"));
    }
    if (!entrada || typeof entrada !== "object") return paraResponse(erro(400, "campo_invalido"));
    const perfilId = await deps.porta.perfilDoAuth(authId);
    if (!perfilId) return paraResponse(erro(401, "nao_autenticado"));
    return paraResponse(await conectar(perfilId, entrada as Record<string, unknown>, deps));
  };
}
