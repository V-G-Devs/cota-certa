import { ErroDominio } from "./erros.ts";

/**
 * Divide `totalCt` proporcionalmente a `pesos` pelo método do maior resto (01 §8.4).
 * Centavos que sobram vão para os maiores restos; empate decidido por `desempate` crescente
 * (o número da cota), nunca pela posição no array. A soma do resultado é sempre `totalCt`.
 * `ordemResto[i]` é a posição (1 a N) da entrada `i` na ordenação por resto.
 */
export function distribuirMaiorRestoDetalhado(
  totalCt: number,
  pesos: number[],
  desempate: number[],
): { valores: number[]; ordemResto: number[] } {
  if (!Number.isSafeInteger(totalCt) || totalCt < 0) {
    throw new ErroDominio("total_invalido");
  }
  if (pesos.length === 0 || pesos.length !== desempate.length) {
    throw new ErroDominio("entrada_invalida");
  }
  if (!desempate.every((d) => Number.isSafeInteger(d))) {
    throw new ErroDominio("entrada_invalida", "desempate não inteiro");
  }
  if (new Set(desempate).size !== desempate.length) {
    throw new ErroDominio("entrada_invalida", "desempate repetido");
  }
  if (!pesos.every((p) => Number.isSafeInteger(p) && p >= 0)) {
    throw new ErroDominio("pesos_invalidos");
  }
  const w = pesos.reduce((s, p) => s + BigInt(p), 0n);
  if (w === 0n) throw new ErroDominio("pesos_invalidos", "soma zero");

  const total = BigInt(totalCt);
  const parcelas = pesos.map((p) => (total * BigInt(p)) / w);
  const restos = pesos.map((p) => (total * BigInt(p)) % w);
  const indices = pesos.map((_, i) => i).sort((a, b) => {
    if (restos[a] !== restos[b]) return restos[a] > restos[b] ? -1 : 1;
    return desempate[a] - desempate[b];
  });
  const faltam = Number(total - parcelas.reduce((s, p) => s + p, 0n));
  const valores = parcelas.map(Number);
  const ordemResto = new Array<number>(pesos.length);
  indices.forEach((i, pos) => {
    ordemResto[i] = pos + 1;
    if (pos < faltam) valores[i] += 1;
  });
  return { valores, ordemResto };
}

/** Como `distribuirMaiorRestoDetalhado`, só os valores (na ordem da entrada). */
export function distribuirMaiorResto(
  totalCt: number,
  pesos: number[],
  desempate: number[],
): number[] {
  return distribuirMaiorRestoDetalhado(totalCt, pesos, desempate).valores;
}
