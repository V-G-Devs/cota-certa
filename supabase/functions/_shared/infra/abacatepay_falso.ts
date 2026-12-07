// Fake em memória do AbacatePay para os testes da F16. Simula PAID, timeout e indisponibilidade.
import {
  type ClienteAbacatePay,
  type CobrancaPix,
  ErroAbacatePay,
  type NovaCobranca,
  VALIDADE_MINIMA_S,
  VALOR_MINIMO_CT,
} from "./abacatepay.ts";

export class ClienteAbacatePayFalso implements ClienteAbacatePay {
  cobrancas: CobrancaPix[] = [];
  webhooks: { id: string; nome: string; endpoint: string; segredo: string; eventos: string[] }[] =
    [];
  removidos: string[] = [];
  /** Quantas criações ainda gravam a cobrança e depois lançam timeout (resposta perdida). */
  timeoutDepoisDeCriar = 0;
  indisponivel = false;
  /** Operações sem permissão na chave: "cobranca", "webhook". */
  semPermissao = new Set<string>();
  chamadasCriar = 0;
  private seq = 0;

  /** Erro simulado para a operação, ou null. Os métodos rejeitam (nunca lançam síncrono). */
  private falha(op?: string): ErroAbacatePay | null {
    if (this.indisponivel) return new ErroAbacatePay("indisponivel", 503);
    if (op && this.semPermissao.has(op)) return new ErroAbacatePay("sem_permissao", 401);
    return null;
  }

  criarCobrancaPix(e: NovaCobranca): Promise<CobrancaPix> {
    this.chamadasCriar++;
    const erro = this.falha("cobranca");
    if (erro) return Promise.reject(erro);
    if (e.valorCt < VALOR_MINIMO_CT || e.expiraEmSegundos < VALIDADE_MINIMA_S) {
      return Promise.reject(new ErroAbacatePay("invalido", 422));
    }
    const c: CobrancaPix = {
      id: `pix_char_falso_${++this.seq}`,
      valorCt: e.valorCt,
      status: "PENDING",
      brCode: `00020101021226950014br.gov.bcb.pix${this.seq}`,
      brCodeBase64: "data:image/png;base64,AAAA",
      expiraEm: new Date(Date.now() + e.expiraEmSegundos * 1000).toISOString(),
      taxaCt: 80,
      referencia: e.referencia,
      devMode: true,
    };
    this.cobrancas.push(c);
    if (this.timeoutDepoisDeCriar > 0) {
      this.timeoutDepoisDeCriar--;
      return Promise.reject(new ErroAbacatePay("indisponivel", 0));
    }
    return Promise.resolve({ ...c });
  }

  consultarCobranca(id: string): Promise<CobrancaPix> {
    const erro = this.falha();
    if (erro) return Promise.reject(erro);
    const c = this.cobrancas.find((x) => x.id === id);
    if (!c) return Promise.reject(new ErroAbacatePay("nao_encontrada", 200));
    return Promise.resolve({ ...c });
  }

  listarCobrancas({ referencia }: { referencia: string }): Promise<CobrancaPix[]> {
    const erro = this.falha();
    if (erro) return Promise.reject(erro);
    return Promise.resolve(
      this.cobrancas.filter((c) => c.referencia === referencia).map((c) => ({ ...c })),
    );
  }

  criarWebhook(
    e: { nome: string; endpoint: string; segredo: string; eventos: string[] },
  ): Promise<{ id: string }> {
    const erro = this.falha("webhook");
    if (erro) return Promise.reject(erro);
    const id = `webh_falso_${++this.seq}`;
    this.webhooks.push({ id, ...e });
    return Promise.resolve({ id });
  }

  removerWebhook(id: string): Promise<void> {
    const erro = this.falha();
    if (erro) return Promise.reject(erro);
    this.removidos.push(id);
    this.webhooks = this.webhooks.filter((w) => w.id !== id);
    return Promise.resolve();
  }

  /** Simula o pagamento (o que o webhook transparent.completed avisaria). */
  pagar(id: string, status: CobrancaPix["status"] = "PAID") {
    const c = this.cobrancas.find((x) => x.id === id);
    if (!c) throw new Error(`cobrança ${id} inexistente no falso`);
    c.status = status;
  }
}
