import { montarBrCode } from "../_shared/dominio/pix_brcode.ts";

/** Pix de R$ 0,01 para a chave do organizador, txid `TESTE<codigo>` (D-13.28). Sem I/O. */
export function montarPixTeste(
  e: { chave: string; nomeRecebedor: string; codigo: string },
): string {
  return montarBrCode({
    chave: e.chave,
    nomeRecebedor: e.nomeRecebedor,
    cidade: "BRASIL",
    valorCt: 1,
    txid: ("TESTE" + e.codigo).slice(0, 25),
  });
}

export type ResultadoRpc = {
  data: unknown;
  error: { code?: string; message: string } | null;
};

export type Dependencias = {
  /** `sub` do JWT validado pelo Auth, ou null se o token não vale. */
  usuarioDoToken: (token: string) => Promise<string | null>;
  /** `public.servico_pix_teste` com a chave de serviço. */
  servicoPixTeste: (bolaoId: string, authId: string) => Promise<ResultadoRpc>;
};

export const CORS: Record<string, string> = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, x-client-info, apikey, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
};

function json(status: number, corpo: unknown): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { ...CORS, "content-type": "application/json" },
  });
}

const STATUS: Record<string, number> = { sem_permissao: 403, chave_pix_ausente: 409 };

type DadosPix = { chave: string; nome_recebedor: string; mascara: string; codigo: string };

/**
 * POST { bolao_id } com o JWT do usuário → { copia_e_cola, valor_ct, nome_recebedor, mascara }.
 * O usuário vem só do JWT; o serviço confere se ele é o organizador antes de ler a chave.
 * A chave em claro só sai dentro do copia e cola.
 */
export async function tratarPixTeste(req: Request, d: Dependencias): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { status: 200, headers: CORS });
  if (req.method !== "POST") return json(405, { erro: "metodo_invalido" });
  const auth = req.headers.get("authorization");
  if (!auth?.startsWith("Bearer ")) return json(401, { erro: "nao_autenticado" });
  const authId = await d.usuarioDoToken(auth.slice(7));
  if (!authId) return json(401, { erro: "nao_autenticado" });

  let corpo: { bolao_id?: unknown };
  try {
    corpo = await req.json();
  } catch {
    return json(400, { erro: "campo_invalido" });
  }
  if (typeof corpo?.bolao_id !== "string" || corpo.bolao_id === "") {
    return json(400, { erro: "campo_invalido" });
  }

  const { data, error } = await d.servicoPixTeste(corpo.bolao_id, authId);
  if (error) {
    if (error.code !== "P0001") return json(500, { erro: "erro_inesperado" });
    return json(STATUS[error.message] ?? 400, { erro: error.message });
  }
  const p = data as DadosPix;
  return json(200, {
    copia_e_cola: montarPixTeste({
      chave: p.chave,
      nomeRecebedor: p.nome_recebedor,
      codigo: p.codigo,
    }),
    valor_ct: 1,
    nome_recebedor: p.nome_recebedor,
    mascara: p.mascara,
  });
}
