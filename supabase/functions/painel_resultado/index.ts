// Edge `painel_resultado` (F11.9): porta da equipe para o painel X09.
// Publicada com verificação de JWT do Supabase; tira o operador do JWT e chama `interno.*`.
import { createClient } from "npm:@supabase/supabase-js@2";
import { comBanco, type Sql } from "../_shared/infra/banco.ts";
import { criarHandler, ErroPainel, type ResultadoRegistro, type VersaoBanco } from "./acoes.ts";

function converterErroPg(erro: unknown): never {
  if (erro && typeof erro === "object" && "code" in erro && erro.code === "P0001") {
    const codigo = "message" in erro && typeof erro.message === "string"
      ? erro.message
      : "erro_inesperado";
    throw new ErroPainel(codigo, codigo === "sem_permissao" ? 403 : 409);
  }
  throw erro;
}

if (import.meta.main) {
  const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const tokenTarefas = Deno.env.get("TOKEN_TAREFAS") ?? Deno.env.get("TOKEN_SERVICO") ?? "";

  const servico = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  Deno.serve(
    criarHandler({
      resolverUsuario: async (jwt) => {
        const { data, error } = await servico.auth.getUser(jwt);
        if (error || !data.user) return null;
        const { data: claims, error: erroClaims } = await servico.auth.getClaims(jwt);
        if (erroClaims || claims?.claims.sub !== data.user.id) return null;
        const { data: perfil, error: erroPerfil } = await servico
          .from("perfil")
          .select("id")
          .eq("auth_id", data.user.id)
          .maybeSingle();
        if (erroPerfil || !perfil?.id) return null;
        return { authId: data.user.id, perfilId: String(perfil.id), aal: claims.claims.aal };
      },
      temPapelResultado: async (perfilId) => {
        return await comBanco(async (sql) => {
          const rows = await sql<{ ok: boolean }[]>`
            select exists (
              select 1
                from public.equipe_papel e
               where e.perfil_id = ${perfilId}::uuid
                 and e.papel = 'resultado'
                 and e.ativo
                 and e.revogado_em is null
            ) as ok
          `;
          return rows[0]?.ok === true;
        });
      },
      listarVersoes: async (concursoId, operadorId) => {
        return await comBanco(async (sql) => {
          const rows = await sql<VersaoBanco[]>`
            select r.id,
                   r.versao,
                   r.estado,
                   r.origem,
                   r.dezenas,
                   r.faixas,
                   r.criado_em::text as criado_em,
                   r.confirmado_em::text as confirmado_em,
                   r.motivo_divergencia,
                   (select count(*)::int
                      from public.resultado_confirmacao rc
                     where rc.resultado_id = r.id) as confirmacoes,
                   exists (
                     select 1
                       from public.resultado_confirmacao rc
                      where rc.resultado_id = r.id
                        and rc.operador_id = ${operadorId}::uuid
                   ) as confirmado_pelo_operador
              from public.resultado r
             where r.concurso_id = ${concursoId}::uuid
             order by r.versao desc
          `;
          return rows;
        });
      },
      proporResultado: async (args) => {
        return await comBanco((sql) =>
          sql.begin(async (tx) => {
            try {
              await tx`select set_config('request.jwt.claims', '{"role":"service_role"}', true)`;
              const faixasJson = sql.json(args.faixas as Parameters<Sql["json"]>[0]);
              const rows = await tx<ResultadoRegistro[]>`
                select r.id, r.concurso_id, r.versao, r.estado, r.origem, r.dezenas, r.faixas,
                       r.criado_em::text as criado_em, r.confirmado_em::text as confirmado_em,
                       r.motivo_divergencia
                  from interno.propor_resultado(
                    ${args.concursoId}::uuid,
                    'manual'::text,
                    ${args.dezenas}::smallint[],
                    ${faixasJson},
                    null::bytea,
                    ${args.operadorId}::uuid,
                    ${args.motivoDivergencia}::text
                  ) r
              `;
              return rows[0];
            } catch (erro) {
              converterErroPg(erro);
            }
          })
        );
      },
      confirmarResultado: async (args) => {
        return await comBanco((sql) =>
          sql.begin(async (tx) => {
            try {
              await tx`select set_config('request.jwt.claims', '{"role":"service_role"}', true)`;
              const faixasJson = sql.json(args.faixas as Parameters<Sql["json"]>[0]);
              const rows = await tx<ResultadoRegistro[]>`
                select r.id, r.concurso_id, r.versao, r.estado, r.origem, r.dezenas, r.faixas,
                       r.criado_em::text as criado_em, r.confirmado_em::text as confirmado_em,
                       r.motivo_divergencia
                  from interno.confirmar_resultado(
                    ${args.resultadoId}::uuid,
                    ${args.operadorId}::uuid,
                    ${args.dezenas}::smallint[],
                    ${faixasJson},
                    ${args.chave}::text
                  ) r
              `;
              return rows[0];
            } catch (erro) {
              converterErroPg(erro);
            }
          })
        );
      },
      dispararProcessamento: async (concursoId) => {
        if (!tokenTarefas) return;
        const itens = await comBanco(async (sql) => {
          // Reserva o lote como o cron (sem despachar de novo o que o cron já mandou).
          return await sql<{ bolao_id: string; resultado_id: string }[]>`
            select p.bolao_id, p.resultado_id
              from interno.reservar_processamento_resultado(50, ${concursoId}::uuid) p
          `;
        });
        if (itens.length === 0) return;
        await fetch(`${supabaseUrl.replace(/\/$/, "")}/functions/v1/processar_resultado`, {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            Authorization: `Bearer ${tokenTarefas}`,
          },
          body: JSON.stringify({ itens }),
        });
      },
    }),
  );
}
