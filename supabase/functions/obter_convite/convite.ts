// Edge `obter_convite` (F05.2), sem I/O: o visitante lê o convite /b/CODIGO sem conta.
// O IP só entra como SHA-256 (limite por IP no banco); o usuário logado vem do JWT validado.

export type MinhaSituacao = {
  papel: string;
  cotas: number;
  reserva_ativa_id: string | null;
  fila: {
    id: string;
    motivo: string;
    estado: string;
    posicao: number | null;
    quantidade: number;
    oferta_ate: string | null;
  } | null;
  /** Num bolão com aprovação, já pode reservar (PGX-399). */
  entrada_liberada: boolean;
  aceite_versao: number | null;
  reaceite_pendente: boolean;
};

/** Espelha `interno.resumo_convite`. Fora de `aberto`, `bolao` só tem nome, estado e fecha_em. */
export type ResumoConvite = {
  situacao: "ok" | "inexistente" | "revogado" | "limite";
  bolao?: {
    id?: string;
    nome: string;
    cor?: string;
    estado: string;
    concurso?: {
      numero: number;
      nome: string;
      sorteio_previsto_em: string;
      encerra_apostas_em: string;
    };
    organizador?: { nome_curto: string; iniciais: string; verificado: boolean };
    cota_ct?: number;
    total_cotas?: number;
    max_por_pessoa?: number;
    fecha_em: string;
    exige_aprovacao?: boolean;
  };
  contagens?: {
    livres: number;
    reservadas: number;
    pagas: number;
    disponiveis: number;
    participantes: number;
  };
  lotado?: boolean;
  combinados?: { versao: number; hash_hex: string; itens: string[] };
  minha_situacao?: MinhaSituacao | null;
};

/** Mesma regra de `interno.normalizar_codigo`: só A–Z e 0–9, maiúsculas. */
export function normalizarCodigo(codigo: string): string {
  return codigo.replace(/[^A-Za-z0-9]/g, "").toUpperCase();
}

export function respostaConvite(resumo: ResumoConvite): { status: number; corpo: unknown } {
  switch (resumo.situacao) {
    case "ok":
      return { status: 200, corpo: resumo };
    case "revogado":
      return { status: 410, corpo: { erro: "convite_revogado" } };
    case "limite":
      return { status: 429, corpo: { erro: "muitas_tentativas" } };
    default:
      return { status: 404, corpo: { erro: "convite_inexistente" } };
  }
}

/** Primeiro item de `x-forwarded-for` (o proxy do Supabase acrescenta os seus depois). */
export function ipDaRequisicao(req: Request): string {
  return (req.headers.get("x-forwarded-for") ?? "").split(",")[0].trim();
}

export async function hashIp(ip: string): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(`ip-v1|${ip}`));
  return Array.from(new Uint8Array(d), (b) => b.toString(16).padStart(2, "0")).join("");
}

export type ResultadoRpc = {
  data: unknown;
  error: { code?: string; message: string } | null;
};

export type Dependencias = {
  /** `sub` do JWT validado pelo Auth, ou null. */
  usuarioDoToken: (token: string) => Promise<string | null>;
  /** `public.servico_obter_convite` com a chave de serviço. */
  servicoObterConvite: (
    codigo: string,
    authId: string | null,
    ipHash: string,
  ) => Promise<ResultadoRpc>;
};

export const CORS: Record<string, string> = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, x-client-info, apikey, content-type",
  "access-control-allow-methods": "GET, OPTIONS",
};

function json(status: number, corpo: unknown): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { ...CORS, "content-type": "application/json", "cache-control": "no-store" },
  });
}

/** GET ?codigo= → 200 resumo / 404 / 410 / 429. Token inválido não bloqueia: vira visitante. */
export async function tratarObterConvite(req: Request, d: Dependencias): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { status: 200, headers: CORS });
  if (req.method !== "GET") return json(405, { erro: "metodo_invalido" });
  const codigo = normalizarCodigo(new URL(req.url).searchParams.get("codigo") ?? "");
  if (codigo.length < 4 || codigo.length > 12) return json(404, { erro: "convite_inexistente" });

  let authId: string | null = null;
  const auth = req.headers.get("authorization");
  if (auth?.startsWith("Bearer ")) authId = await d.usuarioDoToken(auth.slice(7));

  const { data, error } = await d.servicoObterConvite(
    codigo,
    authId,
    await hashIp(ipDaRequisicao(req)),
  );
  if (error) return json(500, { erro: "erro_inesperado" });
  const { status, corpo } = respostaConvite(data as ResumoConvite);
  return json(status, corpo);
}
