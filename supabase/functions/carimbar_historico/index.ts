// Edge de serviço `carimbar_historico` (F10.5): consome carimbos pendentes e ancora a ponta
// do histórico via RFC 3161. Credenciais e URL do TSA vêm só dos secrets da Edge (D-11).
import { comBanco } from "../_shared/infra/banco.ts";
import { carimbar, type CarimboPendente, tokenIgual } from "./tsa.ts";

const tokenServico = Deno.env.get("TOKEN_SERVICO") ?? "";
const tsaUrl = Deno.env.get("CARIMBO_TEMPO_URL") ?? "";
const tsaNome = Deno.env.get("CARIMBO_TEMPO_NOME") ?? "tsa";
const tsaCredencial = Deno.env.get("CARIMBO_TEMPO_CREDENCIAL") ?? "";

function jsonResposta(status: number, corpo: unknown): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { "content-type": "application/json" },
  });
}

function bytesParaHex(bytes: Uint8Array): string {
  let s = "";
  for (let i = 0; i < bytes.length; i++) {
    s += bytes[i].toString(16).padStart(2, "0");
  }
  return s;
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method !== "POST") {
    return jsonResposta(405, { codigo: "metodo_nao_permitido" });
  }

  const auth = req.headers.get("Authorization") ?? "";
  const recebido = auth.startsWith("Bearer ") ? auth.slice(7) : "";
  if (!tokenServico || !recebido || !tokenIgual(recebido, tokenServico)) {
    return jsonResposta(401, { codigo: "nao_autorizado" });
  }

  if (!tsaUrl) {
    return jsonResposta(503, { codigo: "tsa_nao_configurado" });
  }

  try {
    const resumo = await comBanco(async (sql) => {
      const linhas = await sql<{ id: string; hash_hex: string }[]>`
        select id, encode(hash_ancorado, 'hex') as hash_hex
          from interno.carimbos_pendentes(20)
      `;
      const pendentes: CarimboPendente[] = linhas.map((l) => ({
        id: l.id,
        hash_ancorado_hex: l.hash_hex,
      }));

      return await carimbar(pendentes, {
        emissor: tsaNome,
        postTsa: async (reqDer) => {
          const headers: Record<string, string> = {
            "Content-Type": "application/timestamp-query",
          };
          if (tsaCredencial) {
            headers["Authorization"] = tsaCredencial;
          }
          const resp = await fetch(tsaUrl, {
            method: "POST",
            headers,
            body: reqDer as BodyInit,
          });
          if (!resp.ok) {
            throw new Error(`tsa_http_${resp.status}`);
          }
          return new Uint8Array(await resp.arrayBuffer());
        },
        gravar: async (id, emissor, token, carimbadoEm) => {
          const tokenHex = bytesParaHex(token);
          await sql`
            select interno.gravar_carimbo(
              ${id}::uuid,
              ${emissor}::text,
              decode(${tokenHex}::text, 'hex'),
              ${carimbadoEm.toISOString()}::timestamptz
            )
          `;
        },
        falhar: async (id, erro) => {
          await sql`
            select interno.falhar_carimbo(${id}::uuid, ${erro}::text)
          `;
        },
      });
    });

    return jsonResposta(200, resumo);
  } catch {
    return jsonResposta(500, { codigo: "erro_interno" });
  }
});
