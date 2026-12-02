import { canonicalizar } from "./jcs.ts";
import { sha256Bytes, sha256Hex } from "./hash.ts";
import { ErroDominio } from "./erros.ts";
import { VERSOES } from "./versao.ts";

const SEMENTE_HEX = /^[0-9a-f]{64}$/;

function exigirSemente(sementeHex: string): void {
  if (!SEMENTE_HEX.test(sementeHex)) throw new ErroDominio("semente_invalida");
}

/**
 * Compromisso da semente gravado na publicação (D-13.12):
 * `sha256Hex(canonicalizar(["semente-v1", bolaoId minúsculo, sementeHex]))`.
 */
export async function compromissoSemente(bolaoId: string, sementeHex: string): Promise<string> {
  exigirSemente(sementeHex);
  return await sha256Hex(canonicalizar([VERSOES.semente, bolaoId.toLowerCase(), sementeHex]));
}

/** Entrada congelada no fechamento. `ranking` = pares `[dezena, votos]`; a ordem não importa. */
export type EntradaFechamento = {
  compromissoHex: string;
  formato: string;
  modoNumeros: string;
  ranking: [number, number][];
};

/** Hash da entrada do fechamento (`entrada-v1`, mesmo texto de `interno.canonico_entrada_v1`). */
export async function calcularEntradaHash(e: EntradaFechamento): Promise<string> {
  const vistas = new Set<number>();
  for (const [dezena, votos] of e.ranking) {
    if (!Number.isInteger(dezena) || dezena < 1 || dezena > 60 || vistas.has(dezena)) {
      throw new ErroDominio("entrada_invalida", `dezena ${dezena}`);
    }
    if (!Number.isSafeInteger(votos) || votos < 1) {
      throw new ErroDominio("entrada_invalida", `votos ${votos}`);
    }
    vistas.add(dezena);
  }
  const ranking = e.ranking.map(([d, v]) => [d, v]).sort((a, b) => a[0] - b[0]);
  return await sha256Hex(canonicalizar({
    compromisso: e.compromissoHex,
    formato: e.formato,
    modo_numeros: e.modoNumeros,
    ranking,
    v: VERSOES.entrada,
  }));
}

/**
 * Surpresinha `sorteio-v1`: fluxo de bytes = sha256Bytes(canonicalizar(["sorteio-v1", semente,
 * contexto, c])) para c = 0, 1, 2…; bytes >= 256 - (256 mod universo) são descartados (sem viés de
 * módulo); valor = (b mod universo) + 1, sem reposição. O fluxo continua entre os jogos.
 * Cada jogo sai em ordem crescente. O Dart (`app/lib/dominio/verificacao/semente.dart`) repete.
 */
export async function gerarSurpresinha(
  sementeHex: string,
  contexto: string,
  quantidade: number,
  universo = 60,
  dezenas = 6,
): Promise<number[][]> {
  exigirSemente(sementeHex);
  if (!Number.isInteger(universo) || universo < 1 || universo > 255) {
    throw new ErroDominio("parametro_invalido", "universo");
  }
  if (!Number.isInteger(dezenas) || dezenas < 1 || dezenas > universo) {
    throw new ErroDominio("parametro_invalido", "dezenas");
  }
  if (!Number.isSafeInteger(quantidade) || quantidade < 0) {
    throw new ErroDominio("parametro_invalido", "quantidade");
  }
  const limite = 256 - (256 % universo);
  let contador = 0;
  let bloco: Uint8Array = new Uint8Array(0);
  let pos = 0;
  const proximoByte = async (): Promise<number> => {
    if (pos >= bloco.length) {
      bloco = await sha256Bytes(canonicalizar([VERSOES.sorteio, sementeHex, contexto, contador]));
      contador++;
      pos = 0;
    }
    return bloco[pos++];
  };

  const jogos: number[][] = [];
  for (let j = 0; j < quantidade; j++) {
    const escolhidas = new Set<number>();
    while (escolhidas.size < dezenas) {
      const b = await proximoByte();
      if (b >= limite) continue;
      escolhidas.add((b % universo) + 1);
    }
    jogos.push([...escolhidas].sort((a, b) => a - b));
  }
  return jogos;
}
