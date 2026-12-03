// Edge de serviço `processar_rateio` (F12.3):
// - POST {bolao_id, modo: "estimativa"} com token das tarefas (cron)
// - POST {bolao_id, modo: "liquido", recebido_ct, comprovante_id, justificativa} com JWT do organizador
import { createClient } from "npm:@supabase/supabase-js@2";
import { comBanco, type Sql } from "../_shared/infra/banco.ts";
import { criarHandler, type RpcRateio } from "./rateio.ts";

const tokenTarefas = Deno.env.get("TOKEN_TAREFAS") ?? Deno.env.get("TOKEN_SERVICO") ?? "";

const servico = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false, autoRefreshToken: false } },
);

const rpcBanco: RpcRateio = (nome, params) =>
  comBanco((sql) =>
    sql.begin(async (tx) => {
      await tx`select set_config('request.jwt.claims', '{"role":"service_role"}', true)`;
      if (nome === "ler_entrada_rateio") {
        const rows = await tx<{ entrada: unknown }[]>`
          select interno.ler_entrada_rateio(${String(params.p_bolao_id)}::uuid) as entrada
        `;
        return rows[0].entrada;
      }
      const calcJson = sql.json(params.p_calculo as Parameters<Sql["json"]>[0]);
      const ator = params.p_ator_id ? String(params.p_ator_id) : null;
      const rows = await tx<{ res: unknown }[]>`
        select row_to_json(
          interno.calcular_rateio(
            ${String(params.p_bolao_id)}::uuid,
            ${String(params.p_resultado_id)}::uuid,
            ${String(params.p_metodo)}::text,
            ${calcJson},
            ${ator}::uuid
          )
        ) as res
      `;
      return rows[0].res;
    })
  );

if (import.meta.main) {
  Deno.serve(
    criarHandler({
      tokenTarefas,
      resolverAtor: async (jwt) => {
        const { data, error } = await servico.auth.getUser(jwt);
        if (error || !data.user) return null;
        const { data: perfil, error: erroPerfil } = await servico
          .from("perfil")
          .select("id")
          .eq("auth_id", data.user.id)
          .maybeSingle();
        if (erroPerfil || !perfil?.id) return null;
        return String(perfil.id);
      },
      rpc: rpcBanco,
    }),
  );
}
