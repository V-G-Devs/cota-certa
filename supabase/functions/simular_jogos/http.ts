import { simularJogos } from "./simulacao.ts";
import type { Formato } from "../_shared/dominio/montagem.ts";

/** Resultado de `public.ler_rascunho` chamada com o JWT do usuário (forma do supabase-js). */
export type ResultadoRpc = {
  data: unknown;
  error: { code?: string; message: string } | null;
};
export type LerRascunho = (bolaoId: string) => Promise<ResultadoRpc>;

export const CORS: Record<string, string> = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, x-client-info, apikey, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
};

export function json(status: number, corpo: unknown): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { ...CORS, "content-type": "application/json" },
  });
}

const FORMATOS: readonly string[] = ["so6", "equilibrado", "concentrado"];

type Rascunho = {
  cota_ct: number;
  total_cotas: number;
  formato: string;
  regras: { preco_base_ct: number; dezenas_max: number };
};

/**
 * POST { bolao_id, ocupacao_pct?, formato? } com o JWT do organizador → ResumoSimulacao.
 * `criarLeitor(authorization)` devolve a leitura do rascunho feita com o JWT do próprio usuário: a
 * RPC decide a permissão (só o organizador).
 */
export async function tratarSimulacao(
  req: Request,
  criarLeitor: (authorization: string) => LerRascunho,
): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { status: 200, headers: CORS });
  if (req.method !== "POST") return json(405, { erro: "metodo_invalido" });
  const auth = req.headers.get("authorization");
  if (!auth?.startsWith("Bearer ")) return json(401, { erro: "nao_autenticado" });

  let corpo: { bolao_id?: unknown; ocupacao_pct?: unknown; formato?: unknown };
  try {
    corpo = await req.json();
  } catch {
    return json(400, { erro: "campo_invalido" });
  }
  if (typeof corpo?.bolao_id !== "string" || corpo.bolao_id === "") {
    return json(400, { erro: "campo_invalido" });
  }
  const ocupacao = corpo.ocupacao_pct ?? 100;
  if (
    typeof ocupacao !== "number" || !Number.isInteger(ocupacao) || ocupacao < 1 || ocupacao > 100
  ) {
    return json(400, { erro: "campo_invalido" });
  }
  if (corpo.formato !== undefined && !FORMATOS.includes(String(corpo.formato))) {
    return json(400, { erro: "campo_invalido" });
  }

  const { data, error } = await criarLeitor(auth)(corpo.bolao_id);
  if (error) {
    if (error.code !== "P0001") return json(500, { erro: "erro_inesperado" });
    const status = error.message === "sem_permissao" ? 403 : 400;
    return json(status, { erro: error.message });
  }
  const r = data as Rascunho;
  const resumo = await simularJogos({
    cotaCt: r.cota_ct,
    totalCotas: r.total_cotas,
    ocupacaoPct: ocupacao,
    precoBaseCt: r.regras.preco_base_ct,
    maxDezenas: r.regras.dezenas_max,
    formato: (corpo.formato ?? r.formato ?? "so6") as Formato,
  });
  return json(200, resumo);
}
