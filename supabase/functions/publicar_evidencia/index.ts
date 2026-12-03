// Edge `publicar_evidencia` (F10.4): baixa o original com a chave de serviço, valida bytes e hash,
// gera a versão com o código de controle borrado e registra o bilhete via `interno.registrar_bilhete`.
import { createClient } from "npm:@supabase/supabase-js@2";
import { comBanco, type Sql } from "../_shared/infra/banco.ts";
import { criarHandler, ErroPublicacao, type ResultadoBilhete } from "./publicar.ts";

const servico = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false, autoRefreshToken: false } },
);

function converterErroPg(erro: unknown): never {
  if (erro && typeof erro === "object" && "code" in erro && erro.code === "P0001") {
    const mensagem = "message" in erro && typeof erro.message === "string"
      ? erro.message
      : "erro_inesperado";
    throw new ErroPublicacao(mensagem);
  }
  throw erro;
}

Deno.serve(
  criarHandler({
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
    autorizarNoBanco: async (bolaoId, ator) => {
      await comBanco(async (sql) => {
        try {
          await sql`select interno.autorizar_evidencia(${bolaoId}::uuid, ${ator}::uuid)`;
        } catch (erro) {
          converterErroPg(erro);
        }
      });
    },
    originalRegistrado: async (arquivoId) => {
      return await comBanco(async (sql) => {
        const linhas = await sql`select 1 from public.arquivo where id = ${arquivoId}::uuid`;
        return linhas.length > 0;
      });
    },
    apagarPublico: async (path) => {
      await servico.storage.from("bilhetes-publicos").remove([path]);
    },
    baixar: async (path) => {
      const { data, error } = await servico.storage.from("bilhetes-originais").download(path);
      if (error || !data) {
        throw new ErroPublicacao("arquivo_nao_encontrado");
      }
      return new Uint8Array(await data.arrayBuffer());
    },
    apagar: async (path) => {
      await servico.storage.from("bilhetes-originais").remove([path]);
    },
    enviarPublico: async (path, bytes) => {
      const { error } = await servico.storage.from("bilhetes-publicos").upload(path, bytes, {
        contentType: "image/jpeg",
        upsert: false,
      });
      if (error) {
        throw new Error("falha_envio_publico");
      }
    },
    registrar: async (args) => {
      return await comBanco(async (sql) => {
        try {
          const origJson = sql.json(args.original as unknown as Parameters<Sql["json"]>[0]);
          const redJson = sql.json(args.redigido as unknown as Parameters<Sql["json"]>[0]);
          const rows = await sql<{ res: ResultadoBilhete }[]>`
            select interno.registrar_bilhete(
              ${args.bolao_id}::uuid,
              ${args.ator}::uuid,
              ${origJson},
              ${redJson},
              decode(${args.hash_hex}::text, 'hex'),
              ${args.jogo_ids}::uuid[],
              ${args.origem_captura}::text,
              ${args.substitui_id}::uuid
            ) as res
          `;
          return rows[0].res;
        } catch (erro) {
          converterErroPg(erro);
        }
      });
    },
  }),
);
