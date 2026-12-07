// Porta de banco das Edges do AbacatePay (F16) e resposta HTTP comum.
// O adaptador real usa a conexão direta (comBanco) porque as funções ficam no esquema `interno`.
import type { CobrancaPix } from "./abacatepay.ts";
import type { Sql } from "./banco.ts";
import { type ClienteAbacatePay, ErroAbacatePay } from "./abacatepay.ts";

export type ConexaoAberta = {
  id: string;
  status: "testando" | "ativa";
  webhookRef: string | null;
  ambiente: "dev" | "producao";
};

/** Erro de regra vindo do banco (P0001): a mensagem é o código. */
export class ErroRegra extends Error {
  constructor(readonly codigo: string) {
    super(codigo);
    this.name = "ErroRegra";
  }
}

export interface PortaConexao {
  perfilDoAuth(authId: string): Promise<string | null>;
  noBeta(perfilId: string): Promise<boolean>;
  guardarConexao(e: {
    perfilId: string;
    ambiente: "dev" | "producao";
    chave: string;
    webhookSegredo: string;
    taxaPolitica: "organizador" | "orcamento";
  }): Promise<string>;
  definirWebhook(conexaoId: string, webhookRef: string): Promise<void>;
  ativar(conexaoId: string, webhookRef: string | null): Promise<void>;
  /** Marca a limpeza pendente e devolve quantas cobranças ainda precisam de reconciliação.
   * O rollback pode guardar a referência do webhook na mesma transação. */
  desconectar(conexaoId: string, motivo: string, webhookRef?: string): Promise<number>;
  apagarSegredos(conexaoId: string, webhookRef: string | null): Promise<void>;
  conexaoAberta(perfilId: string): Promise<ConexaoAberta | null>;
  lerSegredos(conexaoId: string): Promise<{ chave: string; webhookSegredo: string } | null>;
}

/** Conclui a limpeza após o provedor remover o webhook ou confirmar sua ausência. */
export async function limparConexao(
  conexao: { id: string; webhookRef: string | null },
  carregarCliente: () => Promise<ClienteAbacatePay | null>,
  porta: Pick<PortaConexao, "apagarSegredos">,
): Promise<void> {
  if (conexao.webhookRef !== null) {
    const cliente = await carregarCliente();
    if (!cliente) throw new ErroRegra("segredos_indisponiveis");
    try {
      await cliente.removerWebhook(conexao.webhookRef);
    } catch (e) {
      if (!(e instanceof ErroAbacatePay && e.codigo === "nao_encontrada")) throw e;
    }
  }
  await porta.apagarSegredos(conexao.id, conexao.webhookRef);
}

export function logFalhaLimpeza(fn: string, e: unknown): void {
  const codigo = e instanceof ErroAbacatePay
    ? e.codigo
    : e instanceof ErroRegra && e.codigo === "segredos_indisponiveis"
    ? "segredos_indisponiveis"
    : "erro_interno";
  console.warn(JSON.stringify({ fn, etapa: "limpeza", codigo }));
}

export type Resposta = { status: number; corpo: unknown };

export const CORS: Record<string, string> = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, x-client-info, apikey, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
};

export function paraResponse(r: Resposta): Response {
  return new Response(JSON.stringify(r.corpo), {
    status: r.status,
    headers: { ...CORS, "content-type": "application/json" },
  });
}

/** Segredo do webhook: 32 bytes aleatórios em base64url (43 caracteres; a API exige ≥ 32). */
export function gerarSegredoWebhook(): string {
  const b = crypto.getRandomValues(new Uint8Array(32));
  let bin = "";
  for (const x of b) bin += String.fromCharCode(x);
  return btoa(bin).replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
}

/** Referência (externalId) do Pix de teste da conexão. */
export function referenciaTeste(conexaoId: string): string {
  return `teste:${conexaoId}`;
}

/** D-14.1 previa R$ 0,01. O mínimo da API v2 é 100 centavos. */
export const VALOR_PIX_TESTE_CT = 100;

export function pixTestePago(cobranca: CobrancaPix, conexaoId: string): boolean {
  return cobranca.status === "PAID" && cobranca.valorCt === VALOR_PIX_TESTE_CT &&
    cobranca.referencia === referenciaTeste(conexaoId);
}

/** Ambiente pelo prefixo da chave (pages/comecar/modo-teste). */
export function ambienteDaChave(chave: string): "dev" | "producao" | null {
  if (/^abc_dev_[A-Za-z0-9_-]{4,}$/.test(chave)) return "dev";
  if (/^abc_prod_[A-Za-z0-9_-]{4,}$/.test(chave)) return "producao";
  return null;
}

function regra(erro: unknown): never {
  if (erro && typeof erro === "object" && "code" in erro && erro.code === "P0001") {
    const m = "message" in erro && typeof erro.message === "string" ? erro.message : "erro";
    throw new ErroRegra(m);
  }
  throw erro;
}

/** Adaptador real sobre uma conexão `postgres` (comBanco). */
export function portaConexaoSql(sql: Sql): PortaConexao {
  return {
    async perfilDoAuth(authId) {
      const r = await sql`select id from public.perfil where auth_id = ${authId}::uuid`;
      return r[0]?.id ?? null;
    },
    async noBeta(perfilId) {
      const r = await sql`select public.no_beta_abacatepay(${perfilId}::uuid) as ok`;
      return r[0]?.ok === true;
    },
    async guardarConexao(e) {
      try {
        const r = await sql`select interno.guardar_conexao_abacatepay(${e.perfilId}::uuid,
          ${e.ambiente}, ${e.chave}, ${e.webhookSegredo}, true, ${e.taxaPolitica}) as id`;
        return String(r[0].id);
      } catch (erro) {
        regra(erro);
      }
    },
    async definirWebhook(conexaoId, webhookRef) {
      await sql`select interno.definir_webhook_conexao(${conexaoId}::uuid, ${webhookRef})`;
    },
    async ativar(conexaoId, webhookRef) {
      try {
        await sql`select interno.ativar_conexao_abacatepay(${conexaoId}::uuid, ${webhookRef})`;
      } catch (erro) {
        regra(erro);
      }
    },
    async desconectar(conexaoId, motivo, webhookRef) {
      try {
        if (webhookRef !== undefined) {
          return await sql.begin(async (tx) => {
            const r = await tx`select interno.desconectar_conexao_abacatepay(${conexaoId}::uuid,
              ${motivo}) as n`;
            await tx`select interno.definir_webhook_conexao(${conexaoId}::uuid, ${webhookRef})`;
            return Number(r[0].n);
          });
        }
        const r = await sql`select interno.desconectar_conexao_abacatepay(${conexaoId}::uuid,
          ${motivo}) as n`;
        return Number(r[0].n);
      } catch (erro) {
        regra(erro);
      }
    },
    async apagarSegredos(conexaoId, webhookRef) {
      await sql`select interno.apagar_segredos_conexao(${conexaoId}::uuid, ${webhookRef}::text)`;
    },
    async conexaoAberta(perfilId) {
      const r = await sql`select id, status, webhook_ref, ambiente from public.conexao_abacatepay
        where organizador_id = ${perfilId}::uuid and status in ('testando', 'ativa')
        order by criada_em desc limit 1`;
      if (!r[0]) return null;
      return {
        id: String(r[0].id),
        status: r[0].status,
        webhookRef: r[0].webhook_ref ?? null,
        ambiente: r[0].ambiente,
      };
    },
    async lerSegredos(conexaoId) {
      const r = await sql`select chave, webhook_segredo
        from interno.ler_segredos_conexao(${conexaoId}::uuid)`;
      return r[0] ? { chave: r[0].chave, webhookSegredo: r[0].webhook_segredo } : null;
    },
  };
}
