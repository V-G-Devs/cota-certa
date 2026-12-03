import { sha256Hex } from "../dominio/hash.ts";
import { ipDoCliente } from "../ip_cliente.ts";

const hash = /^[0-9a-f]{64}$/i;

export function normalizarCodigoCota(entrada: string): string | null {
  const codigo = entrada.trim();
  const token = codigo.match(
    /^(?:(?:https:\/\/)?cotacerta\.app\/v\/|CC-[A-Z0-9]+-\d+-)?([a-f0-9]{64})$/i,
  )?.[1];
  return token?.toLowerCase() ?? null;
}

export function normalizarCodigoSelo(
  entrada: string,
): { codigo: string; hashHex: string | null } | null {
  const texto = entrada.trim();
  const hashHex = hash.test(texto) ? texto.toLowerCase() : null;
  const curto = hashHex ? hashHex.slice(0, 8) : texto.replace(/^([a-f0-9]{4})-/i, "$1");
  if (!/^[a-f0-9]{8}$/i.test(curto)) return null;
  return { codigo: `${curto.slice(0, 4)}-${curto.slice(4)}`.toUpperCase(), hashHex };
}

type Consulta = {
  chaveBorda?: string;
  consumir(chave: string): Promise<boolean>;
  porToken(tokenHash: string): Promise<DadosPublicos | null>;
  porSelo(codigo: string, hashHex: string | null): Promise<unknown>;
};

export type DadosPublicos = {
  cota?: {
    numero?: number;
    total_cotas?: number;
    situacao: "paga_incluida" | "reservada_nao_paga" | "ficou_de_fora" | "inativa";
  } | null;
  lista?: { codigo_publico: string } | null;
};

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
  "Access-Control-Allow-Headers": "authorization, apikey, x-client-info, content-type",
};

function json(corpo: unknown, status: number): Response {
  return Response.json(corpo, {
    status,
    headers: { ...cors, "Cache-Control": "no-store", "Referrer-Policy": "no-referrer" },
  });
}

export function criarVerificacao(tipo: "cota" | "lista", deps: Consulta) {
  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
    if (req.method !== "GET") return json({ codigo: "metodo_nao_permitido" }, 405);
    try {
      const ip = ipDoCliente(req, { chaveBorda: deps.chaveBorda }) || "desconhecido";
      if (!(await deps.consumir(`v:${ip}`))) return json({ codigo: "limite_excedido" }, 429);

      const params = new URL(req.url).searchParams;
      const entrada = params.get("codigo") ?? "";
      let dados: unknown = null;
      if (tipo === "cota") {
        const token = normalizarCodigoCota(entrada);
        if (token) dados = await deps.porToken(await sha256Hex(token));
      } else {
        const selo = normalizarCodigoSelo(entrada);
        const hashPedido = params.get("hash");
        const completo = hashPedido === null ? null : normalizarCodigoSelo(hashPedido);
        if (
          selo && (hashPedido === null ||
            (completo?.hashHex && completo.codigo === selo.codigo &&
              (!selo.hashHex || selo.hashHex === completo.hashHex)))
        ) {
          dados = await deps.porSelo(selo.codigo, completo?.hashHex ?? selo.hashHex);
        }
      }
      return dados === null ? json({ codigo: "codigo_nao_encontrado" }, 404) : json(dados, 200);
    } catch {
      return json({ codigo: "erro_interno" }, 500);
    }
  };
}
