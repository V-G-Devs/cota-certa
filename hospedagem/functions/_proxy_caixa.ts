// PGX-477: a CAIXA (WAF Azion) bloqueia o IP do Supabase, mas responde à Cloudflare.
// A Edge `buscar_resultado` busca o resultado oficial por esta rota da borda.
export type ContextoProxy = {
  request: Request;
  params: { concurso?: string | string[] };
  env: { CHAVE_PROXY_CAIXA?: string };
};

const URL_CAIXA = "https://servicebus2.caixa.gov.br/portaldeloterias/api/megasena/";

type Buscar = (request: Request) => Promise<Response>;

function resposta(status: number): Response {
  return new Response(null, { status, headers: { "Cache-Control": "no-store" } });
}

function chaveIgual(a: string, b: string): boolean {
  const enc = new TextEncoder();
  const ba = enc.encode(a);
  const bb = enc.encode(b);
  let diff = ba.length ^ bb.length;
  for (let i = 0; i < Math.max(ba.length, bb.length); i++) diff |= (ba[i] ?? 0) ^ (bb[i] ?? 0);
  return diff === 0;
}

export function criarProxyCaixa(buscar: Buscar = fetch, prazoMs = 6000) {
  return async (ctx: ContextoProxy): Promise<Response> => {
    const esperada = ctx.env.CHAVE_PROXY_CAIXA ?? "";
    const recebida = ctx.request.headers.get("x-cota-chave-proxy") ?? "";
    if (!esperada || !recebida || !chaveIgual(recebida, esperada)) return resposta(401);
    const bruto = ctx.params.concurso;
    const concurso = Array.isArray(bruto) ? bruto[0] : bruto ?? "";
    if (!/^[1-9][0-9]{0,5}$/.test(concurso)) return resposta(400);

    const sinal = AbortSignal.timeout(prazoMs);
    try {
      const caixa = await buscar(
        new Request(`${URL_CAIXA}${concurso}`, {
          headers: { accept: "application/json" },
          redirect: "manual",
          signal: sinal,
        }),
      );
      const texto = await caixa.text();
      if (!caixa.ok) return resposta(502);
      try {
        JSON.parse(texto);
      } catch {
        return resposta(502);
      }
      return new Response(texto, {
        status: 200,
        headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
      });
    } catch {
      return resposta(sinal.aborted ? 504 : 502);
    }
  };
}
