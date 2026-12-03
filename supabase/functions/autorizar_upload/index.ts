// Edge `autorizar_upload` (F10.3): valida formato/tamanho e papel no banco e emite URL assinada
// de upload para o bucket privado `bilhetes-originais` (sem insert direto do cliente).
import { createClient } from "npm:@supabase/supabase-js@2";
import { comBanco } from "../_shared/infra/banco.ts";
import { criarHandler, ErroUpload } from "./autorizar.ts";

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
    throw new ErroUpload(mensagem);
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
    criarUrl: async (path) => {
      const { data, error } = await servico.storage
        .from("bilhetes-originais")
        .createSignedUploadUrl(path);
      if (error || !data) {
        throw new Error("falha_url_assinada");
      }
      return { signedUrl: data.signedUrl, token: data.token };
    },
    novoId: () => crypto.randomUUID(),
  }),
);
