// Adaptador real da PortaWebhook sobre a conexão direta (comBanco): as funções ficam em `interno`.
import type { Sql } from "../_shared/infra/banco.ts";
import type { Entrada, PortaWebhook } from "./processar.ts";

const hex = (b: Uint8Array) => Array.from(b, (x) => x.toString(16).padStart(2, "0")).join("");
const iso = (d: unknown) => (d instanceof Date ? d.toISOString() : String(d));

export function portaWebhookSql(sql: Sql): PortaWebhook {
  return {
    async conexaoWebhook(conexaoId) {
      const r = await sql`select c.ambiente, s.chave, s.webhook_segredo
        from public.conexao_abacatepay c
        cross join lateral interno.ler_segredos_conexao(c.id) s
        where c.id = ${conexaoId}::uuid`;
      return r[0]
        ? { ambiente: r[0].ambiente, chave: r[0].chave, webhookSegredo: r[0].webhook_segredo }
        : null;
    },
    async registrarEntrada(e) {
      const r =
        await sql`select id, nova, estado from interno.registrar_entrada_webhook('abacatepay',
        ${e.ambiente}, ${e.contaRef}, ${e.eventoRef}, decode(${hex(e.digest)}, 'hex'), ${e.tipo},
        ${e.cobrancaRef}, ${sql.json(e.payloadMin as never)})`;
      return { id: String(r[0].id), nova: r[0].nova === true, estado: r[0].estado };
    },
    async lerEntrada(id, reivindicacao) {
      const r = await sql`select id, conta_ref, evento_ref, tipo, cobranca_ref, estado, recebida_em
        from interno.ler_entrada_webhook(${id}::uuid)
        where reivindicacao is not distinct from ${reivindicacao ?? null}::uuid`;
      if (!r[0]) return null;
      const e: Entrada = {
        id: String(r[0].id),
        contaRef: r[0].conta_ref,
        eventoRef: r[0].evento_ref,
        tipo: r[0].tipo,
        cobrancaRef: r[0].cobranca_ref ?? null,
        estado: r[0].estado,
        recebidaEm: iso(r[0].recebida_em),
      };
      return e;
    },
    async marcarEntrada(id, estado, erro, reivindicacao) {
      if (reivindicacao === undefined) {
        await sql`select interno.marcar_entrada_webhook(${id}::uuid, ${estado}, ${erro ?? null})`;
      } else {
        await sql`select interno.marcar_entrada_webhook(${id}::uuid, ${estado}, ${
          erro ?? null
        }, ${reivindicacao}::uuid)`;
      }
    },
    async ativarConexao(conexaoId) {
      await sql`select interno.ativar_conexao_abacatepay(${conexaoId}::uuid, null)`;
    },
    async aplicarPagamento(cobrancaRef, valorCt, taxaCt, pagoEm, entradaId) {
      const r =
        await sql`select interno.aplicar_pagamento_verificado(${cobrancaRef}, ${valorCt}::bigint,
        ${taxaCt}::bigint, ${pagoEm}::timestamptz, ${entradaId}::uuid) as r`;
      return String(r[0].r);
    },
  };
}
