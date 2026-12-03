// Lógica da Edge `limpar_orfaos`: apaga pela API do Storage os uploads que nunca viraram `arquivo`
// (URL assinada emitida e não publicada, ou publicação que caiu no meio). A lista vem de
// `interno.uploads_orfaos`, que só devolve objetos com mais de 24 h; aqui fica a trava extra de
// nunca tocar em bucket que não seja de bilhete.

export type Orfao = { bucket: string; caminho: string };

export type DepsLimpar = {
  listar(): Promise<Orfao[]>;
  remover(bucket: string, caminhos: string[]): Promise<void>;
};

export const BUCKETS_LIMPAVEIS: readonly string[] = ["bilhetes-originais", "bilhetes-publicos"];

export async function limparOrfaos(
  deps: DepsLimpar,
): Promise<{ removidos: number; falhas: number }> {
  const porBucket = new Map<string, string[]>();
  for (const o of await deps.listar()) {
    if (!BUCKETS_LIMPAVEIS.includes(o.bucket)) continue;
    porBucket.set(o.bucket, [...(porBucket.get(o.bucket) ?? []), o.caminho]);
  }

  let removidos = 0;
  let falhas = 0;
  for (const [bucket, caminhos] of porBucket) {
    try {
      await deps.remover(bucket, caminhos);
      removidos += caminhos.length;
    } catch {
      // Fica para a próxima rodada: o objeto continua órfão e volta na lista.
      falhas += caminhos.length;
    }
  }
  return { removidos, falhas };
}

/** Comparação em tempo constante para TOKEN_SERVICO. */
function tokenIgual(a: string, b: string): boolean {
  const enc = new TextEncoder();
  const ba = enc.encode(a);
  const bb = enc.encode(b);
  let diff = ba.length ^ bb.length;
  for (let i = 0; i < Math.max(ba.length, bb.length); i++) {
    diff |= (ba[i] ?? 0) ^ (bb[i] ?? 0);
  }
  return diff === 0;
}

function json(status: number, corpo: unknown): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { "content-type": "application/json" },
  });
}

export function criarHandler(deps: DepsLimpar & { tokenServico: string }) {
  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") return json(405, { codigo: "metodo_nao_permitido" });
    const auth = req.headers.get("Authorization") ?? "";
    const recebido = auth.startsWith("Bearer ") ? auth.slice(7) : "";
    if (!deps.tokenServico || !recebido || !tokenIgual(recebido, deps.tokenServico)) {
      return json(401, { codigo: "nao_autorizado" });
    }
    try {
      return json(200, await limparOrfaos(deps));
    } catch {
      return json(500, { codigo: "erro_interno" });
    }
  };
}
