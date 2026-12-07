// Edge `gerar_pix_cota` (F06.2 + F16.5): prepara o pagamento da reserva e gera o BR Code Pix.
// Valida o JWT do usuário e chama `servico_preparar_pagamento` com a chave de serviço (D-11).
// No modo automático (beta), a cobrança é criada na conta AbacatePay do organizador.
import { createClient } from "npm:@supabase/supabase-js@2";
import { criarClienteAbacatePay } from "../_shared/infra/abacatepay.ts";
import { comBanco } from "../_shared/infra/banco.ts";
import { portaConexaoSql } from "../_shared/infra/conexao_abacatepay.ts";
import { gerarCobrancaAutomatica, type ReservaCriacao } from "./automatico.ts";
import { criarHandler } from "./handler.ts";

const servico = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false, autoRefreshToken: false } },
);

Deno.serve(
  criarHandler({
    verificarJwt: async (jwt) => {
      const { data, error } = await servico.auth.getUser(jwt);
      return error || !data.user ? null : data.user.id;
    },
    chamarRpc: async (nome, params) => {
      const { data, error } = await servico.rpc(nome, params);
      if (error) {
        throw { code: error.code, message: error.message };
      }
      return data;
    },
    cobrancaAutomatica: (pagamentoId) =>
      comBanco((sql) =>
        gerarCobrancaAutomatica(pagamentoId, {
          agora: () => new Date(),
          clienteAbacatePay: (chave) => criarClienteAbacatePay(chave),
          porta: {
            async contexto(id) {
              const r = await sql`select * from interno.contexto_cobranca(${id}::uuid)`;
              const c = r[0];
              if (!c) return null;
              return {
                modo: c.modo,
                noBeta: c.no_beta === true,
                conexaoId: c.conexao_id ?? null,
                conexaoStatus: c.conexao_status ?? null,
                cobrancaRef: c.cobranca_ref ?? null,
                valorCt: Number(c.valor_ct),
                expiraEm: new Date(c.expira_em).toISOString(),
                nomeRecebedor: c.nome_recebedor ?? "",
                estado: c.estado,
              };
            },
            lerSegredos: (id) => portaConexaoSql(sql).lerSegredos(id),
            async reservarCriacao(id, conexaoId) {
              const [r] = await sql<{ reserva: ReservaCriacao }[]>`
                select interno.reservar_criacao_cobranca(${id}::uuid, ${conexaoId}::uuid) as reserva`;
              return r.reserva;
            },
            async registrarCobranca(id, cobrancaRef, contaRef, expiraEm, taxaCt) {
              await sql`select interno.registrar_cobranca_externa(${id}::uuid, ${cobrancaRef},
                ${contaRef}, ${expiraEm || null}::timestamptz, ${taxaCt})`;
            },
          },
        })
      ),
  }),
);
