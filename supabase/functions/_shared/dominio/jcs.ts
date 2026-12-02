import { ErroDominio } from "./erros.ts";

/**
 * Texto canônico JCS (RFC 8785) restrito ao que o domínio usa: `null`, `boolean`, inteiros
 * seguros, `string`, arrays e objetos simples. Chaves ordenadas por unidade UTF-16 (a comparação
 * padrão de `string` do JS), sem espaços. Serializador próprio: não depende de `JSON.stringify`.
 */
export function canonicalizar(valor: unknown): string {
  if (valor === null) return "null";
  if (valor === true) return "true";
  if (valor === false) return "false";
  if (typeof valor === "number") {
    if (!Number.isSafeInteger(valor)) throw new ErroDominio("numero_nao_inteiro", String(valor));
    return valor === 0 ? "0" : String(valor);
  }
  if (typeof valor === "string") return textoCanonico(valor);
  if (Array.isArray(valor)) return `[${valor.map(canonicalizar).join(",")}]`;
  if (typeof valor === "object" && ehObjetoSimples(valor)) {
    const obj = valor as Record<string, unknown>;
    const chaves = Object.keys(obj).sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
    return `{${chaves.map((k) => `${textoCanonico(k)}:${canonicalizar(obj[k])}`).join(",")}}`;
  }
  throw new ErroDominio("valor_invalido", typeof valor);
}

function ehObjetoSimples(v: object): boolean {
  const proto = Object.getPrototypeOf(v);
  return proto === Object.prototype || proto === null;
}

const CURTOS: Record<number, string> = {
  0x08: "\\b",
  0x09: "\\t",
  0x0a: "\\n",
  0x0c: "\\f",
  0x0d: "\\r",
  0x22: '\\"',
  0x5c: "\\\\",
};

function textoCanonico(s: string): string {
  let saida = '"';
  for (let i = 0; i < s.length; i++) {
    const u = s.charCodeAt(i);
    if (u >= 0xd800 && u <= 0xdbff) {
      const prox = i + 1 < s.length ? s.charCodeAt(i + 1) : -1;
      if (prox < 0xdc00 || prox > 0xdfff) throw new ErroDominio("texto_invalido");
      saida += s[i] + s[i + 1];
      i++;
      continue;
    }
    if (u >= 0xdc00 && u <= 0xdfff) throw new ErroDominio("texto_invalido");
    const curto = CURTOS[u];
    if (curto !== undefined) saida += curto;
    else if (u < 0x20) saida += "\\u" + u.toString(16).padStart(4, "0");
    else saida += s[i];
  }
  return saida + '"';
}
