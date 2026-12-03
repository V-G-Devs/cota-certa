// Detecção de MIME pelos magic bytes e pixelização da área do código de controle (F10.4).
import { decode, Image } from "https://deno.land/x/imagescript@1.3.0/mod.ts";

export type MimeSuportado = "image/jpeg" | "image/png" | "image/webp";

export type Area = {
  x: number;
  y: number;
  largura: number;
  altura: number;
};

export function detectarMime(bytes: Uint8Array): MimeSuportado | null {
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return "image/jpeg";
  }
  if (
    bytes.length >= 8 &&
    bytes[0] === 0x89 &&
    bytes[1] === 0x50 &&
    bytes[2] === 0x4e &&
    bytes[3] === 0x47 &&
    bytes[4] === 0x0d &&
    bytes[5] === 0x0a &&
    bytes[6] === 0x1a &&
    bytes[7] === 0x0a
  ) {
    return "image/png";
  }
  if (
    bytes.length >= 12 &&
    bytes[0] === 0x52 && // R
    bytes[1] === 0x49 && // I
    bytes[2] === 0x46 && // F
    bytes[3] === 0x46 && // F
    bytes[8] === 0x57 && // W
    bytes[9] === 0x45 && // E
    bytes[10] === 0x42 && // B
    bytes[11] === 0x50 // P
  ) {
    return "image/webp";
  }
  return null;
}

/**
 * Teto de pixels por foto. Medido com imagescript 1.3 no Deno 2 (pico de RSS do borrarArea):
 * 8 MP ≈ 175–190 MiB, 12 MP ≈ 250 MiB, 24 MP ≈ 390 MiB, 48 MP ≈ 700 MiB. A Edge da Supabase tem
 * 256 MB, então 8 MP é o maior tamanho com folga. O app reduz no navegador o que passar disso.
 */
export const MAX_PIXELS = 8_000_000;

export type Dimensoes = { largura: number; altura: number };

function u16be(b: Uint8Array, i: number): number {
  return (b[i] << 8) | b[i + 1];
}

function u32be(b: Uint8Array, i: number): number {
  return ((b[i] << 24) >>> 0) + (b[i + 1] << 16) + (b[i + 2] << 8) + b[i + 3];
}

function u24le(b: Uint8Array, i: number): number {
  return b[i] | (b[i + 1] << 8) | (b[i + 2] << 16);
}

/** Largura e altura lidas do cabeçalho (sem decodificar), ou null se não der para ler. */
export function dimensoesImagem(bytes: Uint8Array): Dimensoes | null {
  const mime = detectarMime(bytes);
  if (mime === "image/png") {
    if (bytes.length < 24) return null;
    return { largura: u32be(bytes, 16), altura: u32be(bytes, 20) };
  }
  if (mime === "image/webp") {
    if (bytes.length < 30) return null;
    const tipo = String.fromCharCode(bytes[12], bytes[13], bytes[14], bytes[15]);
    if (tipo === "VP8X") {
      return { largura: u24le(bytes, 24) + 1, altura: u24le(bytes, 27) + 1 };
    }
    if (tipo === "VP8L" && bytes[20] === 0x2f) {
      const v = bytes[21] | (bytes[22] << 8) | (bytes[23] << 16) | (bytes[24] << 24);
      return { largura: (v & 0x3fff) + 1, altura: ((v >>> 14) & 0x3fff) + 1 };
    }
    if (tipo === "VP8 " && bytes[23] === 0x9d && bytes[24] === 0x01 && bytes[25] === 0x2a) {
      return {
        largura: (bytes[26] | (bytes[27] << 8)) & 0x3fff,
        altura: (bytes[28] | (bytes[29] << 8)) & 0x3fff,
      };
    }
    return null;
  }
  if (mime === "image/jpeg") {
    let i = 2;
    while (i + 9 < bytes.length) {
      if (bytes[i] !== 0xff) return null;
      const marcador = bytes[i + 1];
      if (marcador === 0xff) {
        i++;
        continue;
      }
      // SOF0..SOF15, menos DHT (C4), JPG (C8) e DAC (CC).
      if (
        marcador >= 0xc0 && marcador <= 0xcf && marcador !== 0xc4 && marcador !== 0xc8 &&
        marcador !== 0xcc
      ) {
        return { largura: u16be(bytes, i + 7), altura: u16be(bytes, i + 5) };
      }
      if (marcador === 0xd8 || (marcador >= 0xd0 && marcador <= 0xd7) || marcador === 0x01) {
        i += 2;
        continue;
      }
      i += 2 + u16be(bytes, i + 2);
    }
    return null;
  }
  return null;
}

export function areaValida(area: unknown): area is Area {
  if (!area || typeof area !== "object") return false;
  const a = area as Record<string, unknown>;
  const { x, y, largura, altura } = a;
  if (
    typeof x !== "number" || !Number.isFinite(x) ||
    typeof y !== "number" || !Number.isFinite(y) ||
    typeof largura !== "number" || !Number.isFinite(largura) ||
    typeof altura !== "number" || !Number.isFinite(altura)
  ) {
    return false;
  }
  return x >= 0 && y >= 0 && largura > 0 && altura > 0 && x <= 1 && y <= 1 &&
    x + largura <= 1.001 && y + altura <= 1.001;
}

/**
 * Pixeliza a área indicada (em frações 0..1) com margem de 10% em cada lado usando blocos de
 * no mínimo 24 px, e re-encoda em JPEG qualidade 80 (removendo metadados EXIF/GPS).
 */
export async function borrarArea(bytes: Uint8Array, area: Area): Promise<Uint8Array> {
  const decodificada = await decode(bytes);
  if (!(decodificada instanceof Image)) {
    throw new Error("imagem_invalida");
  }

  const w = decodificada.width;
  const h = decodificada.height;
  const margemX = area.largura * 0.1;
  const margemY = area.altura * 0.1;

  const x0 = Math.max(0, Math.floor((area.x - margemX) * w));
  const y0 = Math.max(0, Math.floor((area.y - margemY) * h));
  const x1 = Math.min(w, Math.ceil((area.x + area.largura + margemX) * w));
  const y1 = Math.min(h, Math.ceil((area.y + area.altura + margemY) * h));

  const bloco = Math.max(24, Math.floor(Math.min(w, h) / 24));

  for (let by = y0; by < y1; by += bloco) {
    const byFim = Math.min(by + bloco, y1);
    for (let bx = x0; bx < x1; bx += bloco) {
      const bxFim = Math.min(bx + bloco, x1);
      let somaR = 0;
      let somaG = 0;
      let somaB = 0;
      let cont = 0;

      for (let py = by; py < byFim; py++) {
        for (let px = bx; px < bxFim; px++) {
          const [r, g, b] = Image.colorToRGBA(decodificada.getPixelAt(px + 1, py + 1));
          somaR += r;
          somaG += g;
          somaB += b;
          cont++;
        }
      }

      if (cont > 0) {
        const cor = Image.rgbaToColor(
          Math.round(somaR / cont),
          Math.round(somaG / cont),
          Math.round(somaB / cont),
          255,
        );
        for (let py = by; py < byFim; py++) {
          for (let px = bx; px < bxFim; px++) {
            decodificada.setPixelAt(px + 1, py + 1, cor);
          }
        }
      }
    }
  }

  return await decodificada.encodeJPEG(80);
}
