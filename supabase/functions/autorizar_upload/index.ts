// Edge `autorizar_upload` (F10.3 + F12.3): valida formato/tamanho e papel no banco e emite URL
// assinada de upload para buckets privados (bilhetes-originais, comprovantes-resgate e
// comprovantes-repasse), sem escrita direta do cliente.
import { createClient } from "npm:@supabase/supabase-js@2";
import { comBanco } from "../_shared/infra/banco.ts";
import { sha256Hex } from "../_shared/dominio/hash.ts";
import { criarHandler, ErroUpload, TAMANHO_MAX_BYTES } from "./autorizar.ts";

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
    autorizarNoBanco: async (bolaoId, ator, categoria) => {
      await comBanco(async (sql) => {
        try {
          if (categoria === "bilhete_original") {
            await sql`select interno.autorizar_evidencia(${bolaoId}::uuid, ${ator}::uuid)`;
          } else {
            await sql`select interno.autorizar_comprovante_premio(
              ${bolaoId}::uuid,
              ${ator}::uuid,
              ${categoria}::text
            )`;
          }
        } catch (erro) {
          converterErroPg(erro);
        }
      });
    },
    criarUrl: async (path, bucket) => {
      const { data, error } = await servico.storage
        .from(bucket)
        .createSignedUploadUrl(path);
      if (error || !data) {
        throw new Error("falha_url_assinada");
      }
      return { signedUrl: data.signedUrl, token: data.token };
    },
    registrarComprovante: async (p) => {
      const { data, error } = await servico.storage.from(p.bucket).download(p.storageKey);
      if (error || !data || data.size < 1) throw new ErroUpload("comprovante_obrigatorio");
      if (data.size > TAMANHO_MAX_BYTES) throw new ErroUpload("arquivo_grande_demais");
      if (data.type !== p.mime) throw new ErroUpload("formato_nao_suportado");
      const hash = await sha256Hex(new Uint8Array(await data.arrayBuffer()));
      await comBanco(async (sql) => {
        try {
          await sql`select interno.registrar_comprovante_premio(
            ${p.arquivoId}::uuid,
            ${p.bolaoId}::uuid,
            ${p.categoria}::text,
            ${p.bucket}::text,
            ${p.storageKey}::text,
            ${p.mime}::text,
            ${data.size}::bigint,
            decode(${hash}, 'hex'),
            ${p.ator}::uuid
          )`;
        } catch (erro) {
          converterErroPg(erro);
        }
      });
    },
    novoId: () => crypto.randomUUID(),
  }),
);
