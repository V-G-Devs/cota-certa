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

/** Nonce aleatório de 64 bits, positivo e sem zero à esquerda (INTEGER DER mínimo). */
export function novoNonce(): Uint8Array {
  const n = new Uint8Array(8);
  crypto.getRandomValues(n);
  n[0] = (n[0] & 0x7f) | 0x01;
  return n;
}

export function montarPedidoTsa(hashHex: string, nonce: Uint8Array = novoNonce()): Uint8Array {
  const hashBytes = hexParaBytes(hashHex);

  const req = new pkijs.TimeStampReq({
    version: 1,
    messageImprint: new pkijs.MessageImprint({
      hashAlgorithm: new pkijs.AlgorithmIdentifier({ algorithmId: OID_SHA256 }),
      hashedMessage: new asn1js.OctetString({ valueHex: hashBytes }),
    }),
    nonce: new asn1js.Integer({ valueHex: nonce }),
    certReq: true,
  });

  return new Uint8Array(req.toSchema().toBER(false));
}

/** Hex de um INTEGER sem zeros à esquerda, para comparar nonces independentemente da codificação. */
function hexInteiro(bytes: Uint8Array): string {
  return bytesParaHex(bytes).replace(/^(00)+/, "");
}

export type RespostaTsa = {
  concedido: boolean;
  genTime: Date;
  imprintHex: string;
  /** Nonce do TSTInfo em hex (como veio no token) ou null quando o TSA não devolveu nonce. */
  nonceHex: string | null;
};

export function lerRespostaTsa(der: Uint8Array): RespostaTsa {
  const asn1 = asn1js.fromBER(der);
  if (asn1.offset === -1) {
    return { concedido: false, genTime: new Date(0), imprintHex: "", nonceHex: null };
  }

  const resp = new pkijs.TimeStampResp({ schema: asn1.result });
  const status = resp.status?.status;
  const concedido = status === 0 || status === 1;
  if (!concedido || !resp.timeStampToken) {
    return { concedido: false, genTime: new Date(0), imprintHex: "", nonceHex: null };
  }

  const ci = new pkijs.ContentInfo({ schema: resp.timeStampToken.toSchema() });
  const sd = new pkijs.SignedData({ schema: ci.content });
  const eContent = sd.encapContentInfo?.eContent;
  if (!eContent) {
    return { concedido: false, genTime: new Date(0), imprintHex: "", nonceHex: null };
  }

  const tstBytes = extrairOctetBytes(eContent);
  const tstAsn1 = asn1js.fromBER(tstBytes);
  if (tstAsn1.offset === -1) {
    return { concedido: false, genTime: new Date(0), imprintHex: "", nonceHex: null };
  }

  const tstInfo = new pkijs.TSTInfo({ schema: tstAsn1.result });
  const imprintBytes = extrairOctetBytes(tstInfo.messageImprint.hashedMessage);
  return {
    concedido: true,
    genTime: tstInfo.genTime,
    imprintHex: bytesParaHex(imprintBytes),
    nonceHex: tstInfo.nonce
      ? bytesParaHex(new Uint8Array(tstInfo.nonce.valueBlock.valueHexView))
      : null,
  };
}

/** Certificados PEM (um ou mais) das raízes aceitas para o TSA. */
export function lerRaizesPem(pem: string): pkijs.Certificate[] {
  const blocos = pem.match(/-----BEGIN CERTIFICATE-----[\s\S]+?-----END CERTIFICATE-----/g) ?? [];
  return blocos.map((bloco) => {
    const b64 = bloco.replace(/-----[^-]+-----|\s/g, "");
    const der = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
    return new pkijs.Certificate({ schema: asn1js.fromBER(der).result });
  });
}

function derHex(schema: { toSchema(): asn1js.AsnType }): string {
  return bytesParaHex(new Uint8Array(schema.toSchema().toBER(false)));
}

/** Mesmo titular e mesma chave pública: a raiz autoassinada e a versão cruzada dela são a mesma entidade. */
function mesmaEntidade(a: pkijs.Certificate, b: pkijs.Certificate): boolean {
  return derHex(a.subject) === derHex(b.subject) &&
    derHex(a.subjectPublicKeyInfo) === derHex(b.subjectPublicKeyInfo);
}

/**
 * Confere a assinatura CMS do token: o messageDigest dos atributos assinados bate com o TSTInfo e a
 * assinatura confere com o certificado do TSA que veio no token (certReq = true). Com `raizes`,
 * exige também a cadeia até uma delas. Certificados do token que são uma raiz confiável (cópia ou
 * versão cruzada, como a "Trusted Root G4" da DigiCert emitida pela "Assured ID Root CA") saem antes,
 * para a cadeia terminar na raiz configurada e não subir para uma raiz que não confiamos. O pkijs só verifica TSTInfo junto com os dados originais
 * (que não temos: ancoramos um hash), então a verificação é feita como conteúdo `id-data`; o
 * imprint e o nonce são conferidos à parte, em `carimbarItem`.
 */
export async function verificarAssinaturaTsa(
  der: Uint8Array,
  raizes: pkijs.Certificate[],
): Promise<boolean> {
  try {
    const asn1 = asn1js.fromBER(der);
    if (asn1.offset === -1) return false;
    const resp = new pkijs.TimeStampResp({ schema: asn1.result });
    if (!resp.timeStampToken) return false;
    const ci = new pkijs.ContentInfo({ schema: resp.timeStampToken.toSchema() });
    const sd = new pkijs.SignedData({ schema: ci.content });
    if (sd.signerInfos.length !== 1) return false;
    sd.encapContentInfo.eContentType = "1.2.840.113549.1.7.1";
    if (raizes.length > 0 && sd.certificates) {
      sd.certificates = sd.certificates.filter((c) =>
        !(c instanceof pkijs.Certificate && raizes.some((r) => mesmaEntidade(c, r)))
      );
    }
    const r = await sd.verify({
      signer: 0,
      checkChain: raizes.length > 0,
      trustedCerts: raizes,
      extendedMode: true,
    }) as unknown as { signatureVerified?: boolean | null };
    return r.signatureVerified === true;
  } catch {
    return false;
  }
}

export type CarimboPendente = {
  id: string;
  hash_ancorado_hex: string;
};

export type DepsCarimbar = {
  emissor: string;
  /** Raízes aceitas para o certificado do TSA; vazio = confere só a assinatura pelo certificado do token. */
  raizes?: pkijs.Certificate[];
  novoNonce?(): Uint8Array;
  postTsa(reqDer: Uint8Array): Promise<Uint8Array>;
  gravar(id: string, emissor: string, token: Uint8Array, carimbadoEm: Date): Promise<void>;
  falhar(id: string, erro: string): Promise<void>;
};

/**
 * Pede o carimbo de um item e só grava o token concedido que (1) ancora o hash pedido,
 * (2) devolve o nonce deste pedido (não é resposta repetida nem de outro pedido) e
 * (3) tem assinatura válida. Qualquer outra coisa vira falha com nova tentativa.
 */
export async function carimbarItem(item: CarimboPendente, deps: DepsCarimbar): Promise<boolean> {
  try {
    const nonce = deps.novoNonce ? deps.novoNonce() : novoNonce();
    const respDer = await deps.postTsa(montarPedidoTsa(item.hash_ancorado_hex, nonce));
    const parsed = lerRespostaTsa(respDer);
    if (!parsed.concedido) {
      await deps.falhar(item.id, "tsa_recusou");
      return false;
    }
    if (parsed.imprintHex !== item.hash_ancorado_hex.toLowerCase()) {
      await deps.falhar(item.id, "imprint_divergente");
      return false;
    }
    if (parsed.nonceHex === null || parsed.nonceHex.replace(/^(00)+/, "") !== hexInteiro(nonce)) {
      await deps.falhar(item.id, "nonce_divergente");
      return false;
    }
    if (!(await verificarAssinaturaTsa(respDer, deps.raizes ?? []))) {
      await deps.falhar(item.id, "assinatura_invalida");
      return false;
    }
    await deps.gravar(item.id, deps.emissor, respDer, parsed.genTime);
    return true;
  } catch (erro) {
    const msg = erro instanceof Error ? erro.message.slice(0, 200) : "erro_tsa";
    await deps.falhar(item.id, msg);
    return false;
  }
}

export async function carimbar(
  pendentes: CarimboPendente[],
  deps: DepsCarimbar,
): Promise<{ carimbados: number; falhas: number }> {
  let carimbados = 0;
  let falhas = 0;
  for (const item of pendentes) {
    if (await carimbarItem(item, deps)) carimbados++;
    else falhas++;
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
