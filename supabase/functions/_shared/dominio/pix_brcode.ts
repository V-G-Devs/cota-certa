/**
 * BR Code do Pix estático (Manual do BR Code do BCB, EMV QRCPS-MPM). Sem I/O.
 * Implementado na F04.8 pela especificação da F06.2 (a F06 só confere).
 */

/** CRC-16/CCITT-FALSE (polinômio 0x1021, inicial 0xFFFF) sobre os bytes UTF-8; 4 hex maiúsculos. */
export function crc16Ccitt(texto: string): string {
  let crc = 0xffff;
  for (const byte of new TextEncoder().encode(texto)) {
    crc ^= byte << 8;
    for (let i = 0; i < 8; i++) {
      crc = crc & 0x8000 ? ((crc << 1) ^ 0x1021) & 0xffff : (crc << 1) & 0xffff;
    }
  }
  return crc.toString(16).toUpperCase().padStart(4, "0");
}

function normalizar(texto: string, maximo: number): string {
  return texto
    .normalize("NFD")
    .replace(/\p{M}/gu, "")
    .toUpperCase()
    .replace(/[^A-Z0-9 ]/g, "")
    .replace(/ +/g, " ")
    .trim()
    .slice(0, maximo)
    .trimEnd();
}

/** Maiúsculas, sem acentos, só `[A-Z0-9 ]`, espaços colapsados, até 25 caracteres, sem espaço no fim. */
export function normalizarNomeRecebedor(nome: string): string {
  return normalizar(nome, 25);
}

function campo(id: string, valor: string): string {
  return id + String(valor.length).padStart(2, "0") + valor;
}

export type EntradaBrCode = {
  chave: string;
  nomeRecebedor: string;
  cidade: string;
  valorCt: number;
  txid: string;
};

/** Monta o "Pix copia e cola". Erros: `txid_invalido`, `valor_invalido`. */
export function montarBrCode(e: EntradaBrCode): string {
  if (!/^[A-Za-z0-9]{1,25}$/.test(e.txid)) throw new Error("txid_invalido");
  if (!Number.isSafeInteger(e.valorCt) || e.valorCt < 0) throw new Error("valor_invalido");
  const valor = e.valorCt === 0
    ? ""
    : campo("54", `${Math.floor(e.valorCt / 100)}.${String(e.valorCt % 100).padStart(2, "0")}`);
  const semCrc = campo("00", "01") +
    campo("26", campo("00", "br.gov.bcb.pix") + campo("01", e.chave)) +
    campo("52", "0000") +
    campo("53", "986") +
    valor +
    campo("58", "BR") +
    campo("59", normalizarNomeRecebedor(e.nomeRecebedor)) +
    campo("60", normalizar(e.cidade, 15)) +
    campo("62", campo("05", e.txid)) +
    "6304";
  return semCrc + crc16Ccitt(semCrc);
}
