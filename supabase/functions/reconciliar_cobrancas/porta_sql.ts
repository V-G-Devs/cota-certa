// Adaptador real da PortaReconciliar: a porta do webhook mais as consultas da reconciliação.
import type { Sql } from "../_shared/infra/banco.ts";
import { portaConexaoSql } from "../_shared/infra/conexao_abacatepay.ts";
import { portaWebhookSql } from "../webhook_cota/porta_sql.ts";
import type { PortaReconciliar } from "./reconciliar.ts";

const iso = (d: unknown) => (d instanceof Date ? d.toISOString() : d == null ? null : String(d));

export function portaReconciliarSql(sql: Sql): PortaReconciliar {
  return {
    ...portaWebhookSql(sql),
    async entradasParaReprocessar(limite) {
      const r =
        await sql`select id, reivindicacao from interno.entradas_para_reprocessar(${limite}::int)`;
      return r.map((x) => ({ id: String(x.id), reivindicacao: String(x.reivindicacao) }));
    },
    async cobrancasParaReconciliar(limite) {
      const r = await sql`select pagamento_id, cobranca_ref, conexao_id, entrada_recebida_em
        from interno.cobrancas_para_reconciliar(${limite}::int)`;
      return r.map((x) => ({
        pagamentoId: String(x.pagamento_id),
        cobrancaRef: x.cobranca_ref,
        conexaoId: String(x.conexao_id),
        entradaRecebidaEm: iso(x.entrada_recebida_em),
      }));
    },
    async pagamentosSemCobranca() {
      const r = await sql`select p.id, k.conexao_id
        from interno.pagamentos_sem_cobranca(now() - interval '1 hour') p
        join public.chave_pix_historico k on k.id = p.recebedor_versao_id`;
      return r.map((x) => ({ pagamentoId: String(x.id), conexaoId: String(x.conexao_id) }));
    },
    async registrarCobranca(pagamentoId, cobrancaRef, contaRef, expiraEm, taxaCt) {
      await sql`select interno.registrar_cobranca_externa(${pagamentoId}::uuid, ${cobrancaRef}, ${contaRef},
        ${expiraEm || null}::timestamptz, ${taxaCt}::bigint)`;
    },
    async conexoesParaLimpar() {
      const r = await sql`select id, webhook_ref from interno.conexoes_para_limpar()`;
      return r.map((x) => ({ id: String(x.id), webhookRef: x.webhook_ref ?? null }));
    },
    apagarSegredos: portaConexaoSql(sql).apagarSegredos,
  };
}
