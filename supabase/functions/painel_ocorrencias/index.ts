import { createClient } from "npm:@supabase/supabase-js@2";
import { comBanco } from "../_shared/infra/banco.ts";
import type { TransactionSql } from "npm:postgres@3";
import { criarHandler, ErroPainel } from "./acoes.ts";

async function comoServico<T>(fn: (sql: TransactionSql) => Promise<T>): Promise<T> {
  try {
    return await comBanco(async (sql) =>
      await sql.begin(async (tx) => {
        await tx`set local role service_role`;
        return await fn(tx);
      }) as T
    );
  } catch (erro) {
    if (
      erro && typeof erro === "object" && "code" in erro && erro.code === "P0001" &&
      "message" in erro && typeof erro.message === "string" && /^[a-z_]+$/.test(erro.message)
    ) {
      throw new ErroPainel(erro.message);
    }
    throw erro;
  }
}

if (import.meta.main) {
  const servico = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    {
      auth: { persistSession: false, autoRefreshToken: false },
    },
  );

  Deno.serve(criarHandler({
    resolverUsuario: async (jwt) => {
      const { data, error } = await servico.auth.getUser(jwt);
      if (error || !data.user) return null;
      const { data: claims, error: erroClaims } = await servico.auth.getClaims(jwt);
      if (erroClaims || claims?.claims.sub !== data.user.id) return null;

      const { data: perfil, error: erroPerfil } = await servico
        .from("perfil").select("id").eq("auth_id", data.user.id).maybeSingle();
      if (erroPerfil || !perfil?.id) return null;
      return { perfilId: String(perfil.id), aal: claims.claims.aal };
    },
    temPapelTriagem: async (perfilId) => {
      try {
        await comoServico(async (sql) => {
          await sql`select interno.exigir_papel_equipe(${perfilId}::uuid, 'triagem')`;
        });
        return true;
      } catch (erro) {
        if (erro instanceof ErroPainel && erro.codigo === "sem_permissao") return false;
        throw erro;
      }
    },
    listar: ({ operadorId, estado, antesDe }) =>
      comoServico(async (sql) =>
        await sql`
        select * from interno.listar_fila_ocorrencias(${operadorId}::uuid, ${estado}, ${antesDe}::timestamptz)
      `
      ),
    ler: ({ operadorId, ocorrenciaId, motivo }) =>
      comoServico(async (sql) => {
        const [row] = await sql`
          select interno.ler_ocorrencia_equipe(${operadorId}::uuid, ${ocorrenciaId}::uuid, ${motivo}) as ocorrencia
        `;
        return row.ocorrencia;
      }),
    triar: (
      { operadorId, ocorrenciaId, versao, estado, responsavelId, prioridade, notaInterna, motivo },
    ) =>
      comoServico(async (sql) => {
        const [row] = await sql<{ versao: number }[]>`
          select interno.triar_ocorrencia(${operadorId}::uuid, ${ocorrenciaId}::uuid, ${versao},
            ${estado}, ${responsavelId}::uuid, ${prioridade}, ${notaInterna}, ${motivo}) as versao
        `;
        return row.versao;
      }),
  }));
}
