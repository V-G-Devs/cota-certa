import { canonicalizar } from "./jcs.ts";
import { sha256Hex } from "./hash.ts";
import { ErroDominio } from "./erros.ts";

const SEMENTE_HEX = /^[0-9a-f]{64}$/;
const VERSAO_DESEMPATE = "ranking-desempate-v1";

function exigirSemente(sementeHex: string): void {
  if (!SEMENTE_HEX.test(sementeHex)) {
    throw new ErroDominio("semente_invalida");
  }
}

export type VotoDezena = { dezena: number; votos: number };

/**
 * Conta os votos das sugestões (uma sugestão por participante, um voto por participante por dezena,
 * sem peso por cota — reconciliação, item 20). Saída em ordem de transporte (votos desc, dezena asc).
 */
export function contarVotos(sugestoes: number[][]): VotoDezena[] {
  const contagem = new Map<number, number>();
  for (const sugestao of sugestoes) {
    const distintas = new Set<number>(sugestao);
    for (const dezena of distintas) {
      contagem.set(dezena, (contagem.get(dezena) ?? 0) + 1);
    }
  }
  return Array.from(contagem.entries(), ([dezena, votos]) => ({ dezena, votos }))
    .sort((a, b) => b.votos - a.votos || a.dezena - b.dezena);
}

/**
 * Chave determinística de desempate pela semente comprometida (L-35):
 * `sha256Hex(canonicalizar({ dezena, semente: sementeHex, v: "ranking-desempate-v1" }))`.
 */
export async function chaveDesempate(sementeHex: string, dezena: number): Promise<string> {
  exigirSemente(sementeHex);
  return await sha256Hex(canonicalizar({ dezena, semente: sementeHex, v: VERSAO_DESEMPATE }));
}

/**
 * Ordena o ranking por votos decrescentes e, no empate, por `chaveDesempate` crescente
 * (comparação lexicográfica de strings hex minúsculas). Devolve só as dezenas.
 */
export async function ordenarRanking(
  votos: VotoDezena[],
  sementeHex: string,
): Promise<number[]> {
  exigirSemente(sementeHex);
  const comChave = await Promise.all(
    votos.map(async (item) => ({
      dezena: item.dezena,
      votos: item.votos,
      chave: await chaveDesempate(sementeHex, item.dezena),
    })),
  );
  comChave.sort((a, b) => {
    if (b.votos !== a.votos) return b.votos - a.votos;
    return a.chave < b.chave ? -1 : a.chave > b.chave ? 1 : 0;
  });
  return comChave.map((item) => item.dezena);
}
