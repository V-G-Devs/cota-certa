// IP do cliente para limites por IP (L-24). Fonte única para todas as Edges.
//
// Supabase hospedado: a plataforma (Cloudflare na frente) define `cf-connecting-ip` em toda
// requisição e sobrescreve o que o cliente mandar ("the cf-connecting-ip header, which the Supabase
// Platform sets on every request", https://supabase.com/docs/guides/api/query-plans).
// Stack local (Kong, sem Cloudflare): vale o último item do `x-forwarded-for`, o que o gateway
// acrescenta. O primeiro item nunca é usado: quem o escreve é o cliente.
//
// Borda própria (Pages Function de /b/CODIGO, F17.6): ela chama a Edge do servidor, então o
// `cf-connecting-ip` que chega é o da Cloudflare, igual para todos os visitantes. A borda pode
// repassar o IP do visitante em `x-cota-ip-visitante`, que só vale junto com a chave da borda
// (segredo `CHAVE_BORDA_PREVIA`, Infisical, D-17). Sem a chave configurada, o cabeçalho é ignorado.

export const CABECALHO_IP_VISITANTE = "x-cota-ip-visitante";
export const CABECALHO_CHAVE_BORDA = "x-cota-chave-borda";

function iguaisTempoConstante(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return diff === 0;
}

function primeiro(valor: string | null): string {
  return (valor ?? "").split(",")[0].trim();
}

/** IP que o cliente não consegue escolher. Vazio quando a requisição não traz nenhum. */
export function ipDoCliente(req: Request, opcoes: { chaveBorda?: string } = {}): string {
  const chave = opcoes.chaveBorda ?? "";
  const chaveRecebida = req.headers.get(CABECALHO_CHAVE_BORDA) ?? "";
  if (chave !== "" && iguaisTempoConstante(chaveRecebida, chave)) {
    const visitante = primeiro(req.headers.get(CABECALHO_IP_VISITANTE));
    if (visitante !== "") return visitante;
  }
  const plataforma = primeiro(req.headers.get("cf-connecting-ip"));
  if (plataforma !== "") return plataforma;
  const encaminhado = (req.headers.get("x-forwarded-for") ?? "").split(",");
  return encaminhado[encaminhado.length - 1].trim();
}
