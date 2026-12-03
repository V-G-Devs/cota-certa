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
