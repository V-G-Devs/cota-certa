// Cliente RFC 3161 (TSA) puro para a Edge `carimbar_historico` (F10.5).
// Nunca grava token do TSA ou credencial em log.
import * as asn1js from "npm:asn1js@3";
import * as pkijs from "npm:pkijs@3";

export const OID_SHA256 = "2.16.840.1.101.3.4.2.1";

function hexParaBytes(hex: string): Uint8Array {
  const limpo = hex.trim().toLowerCase();
  if (!/^[0-9a-f]{64}$/.test(limpo)) {
    throw new Error("hash_invalido");
  }
  const out = new Uint8Array(32);
  for (let i = 0; i < 32; i++) {
    out[i] = parseInt(limpo.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

function bytesParaHex(bytes: Uint8Array): string {
  let s = "";
  for (let i = 0; i < bytes.length; i++) {
    s += bytes[i].toString(16).padStart(2, "0");
  }
  return s;
}

function extrairOctetBytes(octet: asn1js.OctetString): Uint8Array {
  const vb = octet.valueBlock as unknown as {
    isConstructed?: boolean;
    value?: asn1js.OctetString[];
    valueHexView?: Uint8Array;
  };
  if (vb.isConstructed && Array.isArray(vb.value)) {
    const partes = vb.value.map((p) => extrairOctetBytes(p));
    const total = partes.reduce((acc, p) => acc + p.length, 0);
    const out = new Uint8Array(total);
    let offset = 0;
    for (const p of partes) {
      out.set(p, offset);
      offset += p.length;
    }
    return out;
  }
  return new Uint8Array(vb.valueHexView ?? new Uint8Array(0));
}

export function montarPedidoTsa(hashHex: string): Uint8Array {
  const hashBytes = hexParaBytes(hashHex);
  const nonceBytes = new Uint8Array(8);
  crypto.getRandomValues(nonceBytes);
  nonceBytes[0] &= 0x7f;
  if (nonceBytes.every((b) => b === 0)) nonceBytes[7] = 1;

  const req = new pkijs.TimeStampReq({
    version: 1,
    messageImprint: new pkijs.MessageImprint({
      hashAlgorithm: new pkijs.AlgorithmIdentifier({ algorithmId: OID_SHA256 }),
      hashedMessage: new asn1js.OctetString({ valueHex: hashBytes }),
    }),
    nonce: new asn1js.Integer({ valueHex: nonceBytes }),
    certReq: true,
  });

  return new Uint8Array(req.toSchema().toBER(false));
}

export type RespostaTsa = {
  concedido: boolean;
  genTime: Date;
  imprintHex: string;
};

export function lerRespostaTsa(der: Uint8Array): RespostaTsa {
  const asn1 = asn1js.fromBER(der);
  if (asn1.offset === -1) {
    return { concedido: false, genTime: new Date(0), imprintHex: "" };
  }

  const resp = new pkijs.TimeStampResp({ schema: asn1.result });
  const status = resp.status?.status;
  const concedido = status === 0 || status === 1;
  if (!concedido || !resp.timeStampToken) {
    return { concedido: false, genTime: new Date(0), imprintHex: "" };
  }

  const ci = new pkijs.ContentInfo({ schema: resp.timeStampToken.toSchema() });
  const sd = new pkijs.SignedData({ schema: ci.content });
  const eContent = sd.encapContentInfo?.eContent;
  if (!eContent) {
    return { concedido: false, genTime: new Date(0), imprintHex: "" };
  }

  const tstBytes = extrairOctetBytes(eContent);
  const tstAsn1 = asn1js.fromBER(tstBytes);
  if (tstAsn1.offset === -1) {
    return { concedido: false, genTime: new Date(0), imprintHex: "" };
  }

  const tstInfo = new pkijs.TSTInfo({ schema: tstAsn1.result });
  const imprintBytes = extrairOctetBytes(tstInfo.messageImprint.hashedMessage);
  return {
    concedido: true,
    genTime: tstInfo.genTime,
    imprintHex: bytesParaHex(imprintBytes),
  };
}

export type CarimboPendente = {
  id: string;
  hash_ancorado_hex: string;
};

export type DepsCarimbar = {
  emissor: string;
  postTsa(reqDer: Uint8Array): Promise<Uint8Array>;
  gravar(id: string, emissor: string, token: Uint8Array, carimbadoEm: Date): Promise<void>;
  falhar(id: string, erro: string): Promise<void>;
};

export async function carimbar(
  pendentes: CarimboPendente[],
  deps: DepsCarimbar,
): Promise<{ carimbados: number; falhas: number }> {
  let carimbados = 0;
  let falhas = 0;

  for (const item of pendentes) {
    try {
      const reqDer = montarPedidoTsa(item.hash_ancorado_hex);
      const respDer = await deps.postTsa(reqDer);
      const parsed = lerRespostaTsa(respDer);
      if (!parsed.concedido) {
        await deps.falhar(item.id, "tsa_recusou");
        falhas++;
        continue;
      }
      if (parsed.imprintHex !== item.hash_ancorado_hex.toLowerCase()) {
        await deps.falhar(item.id, "imprint_divergente");
        falhas++;
        continue;
      }
      await deps.gravar(item.id, deps.emissor, respDer, parsed.genTime);
      carimbados++;
    } catch (erro) {
      const msg = erro instanceof Error ? erro.message.slice(0, 200) : "erro_tsa";
      await deps.falhar(item.id, msg);
      falhas++;
    }
  }

  return { carimbados, falhas };
}

export type ConfigTsaHttp = {
  url: string;
  /** Valor do cabeçalho Authorization, só quando o emissor exige (secret CARIMBO_TEMPO_CREDENCIAL). */
  credencial: string;
  tempoLimiteMs: number;
  fetch?: typeof fetch;
};

/**
 * POST RFC 3161 com tempo limite: um TSA que não responde vira falha do item (com nova tentativa e
 * backoff) em vez de prender o lote da Edge até o fim do tempo de execução.
 */
export async function postTsaHttp(reqDer: Uint8Array, cfg: ConfigTsaHttp): Promise<Uint8Array> {
  const headers: Record<string, string> = { "Content-Type": "application/timestamp-query" };
  if (cfg.credencial) headers["Authorization"] = cfg.credencial;
  const sinal = AbortSignal.timeout(cfg.tempoLimiteMs);
  let resp: Response;
  try {
    resp = await (cfg.fetch ?? fetch)(cfg.url, {
      method: "POST",
      headers,
      body: reqDer as BodyInit,
      signal: sinal,
    });
  } catch (erro) {
    if (sinal.aborted) throw new Error("tsa_tempo_esgotado");
    throw erro;
  }
  if (!resp.ok) {
    await resp.body?.cancel();
    throw new Error(`tsa_http_${resp.status}`);
  }
  return new Uint8Array(await resp.arrayBuffer());
}

/** Comparação em tempo constante para TOKEN_SERVICO. */
export function tokenIgual(a: string, b: string): boolean {
  const enc = new TextEncoder();
  const ba = enc.encode(a);
  const bb = enc.encode(b);
  const tamanho = Math.max(ba.length, bb.length);
  let diff = ba.length ^ bb.length;
  for (let i = 0; i < tamanho; i++) {
    diff |= (ba[i] ?? 0) ^ (bb[i] ?? 0);
  }
  return diff === 0;
}
