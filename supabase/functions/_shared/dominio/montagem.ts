import { ErroDominio } from "./erros.ts";

export type Formato = "so6" | "equilibrado" | "concentrado";

const FORMATOS: readonly Formato[] = ["so6", "equilibrado", "concentrado"];

/** C(n, k); 0 se `k < 0` ou `k > n`. Calculado em BigInt; recusa resultado fora do inteiro seguro. */
export function combinacoes(n: number, k: number): number {
  if (!Number.isInteger(n) || !Number.isInteger(k)) throw new ErroDominio("parametro_invalido");
  if (k < 0 || k > n) return 0;
  let r = 1n;
  for (let i = 0; i < k; i++) r = (r * BigInt(n - i)) / BigInt(i + 1);
  if (r > BigInt(Number.MAX_SAFE_INTEGER)) throw new ErroDominio("parametro_invalido", "C(n,k)");
  return Number(r);
}

/** Custo de um jogo de `dezenas` = C(dezenas, 6) × `precoBaseCt` (preço lido da configuração). */
export function custoJogo(dezenas: number, precoBaseCt: number): number {
  if (!Number.isSafeInteger(precoBaseCt) || precoBaseCt <= 0) {
    throw new ErroDominio("parametro_invalido", "preço base");
  }
  const custo = BigInt(combinacoes(dezenas, 6)) * BigInt(precoBaseCt);
  if (custo > BigInt(Number.MAX_SAFE_INTEGER)) throw new ErroDominio("parametro_invalido", "custo");
  return Number(custo);
}

export type Composicao = {
  tamanhos: number[];
  custoCt: number;
  sobraCt: number;
  motivoSobra: "capacidade_canal" | null;
};

/**
 * Composição `montagem-v1` (D-14.1, reconciliação item 18). `tamanhos` = dezenas de cada jogo,
 * em ordem decrescente. Sobra menor que um jogo de 6 não entra.
 *   so6:         só jogos de 6.
 *   equilibrado: metade do orçamento em jogos de 8 (ou de 7, se nenhum de 8 couber).
 *   concentrado: três quartos em um jogo de cada tamanho, de maxDezenas até 7.
 *   todos:       o restante em jogos de 6. `maxJogos` limita a quantidade total.
 */
export function comporFormato(
  formato: Formato,
  orcamentoCt: number,
  precoBaseCt: number,
  maxDezenas: number,
  maxJogos?: number,
): Composicao {
  if (Number.isSafeInteger(orcamentoCt) && orcamentoCt < 0) {
    throw new ErroDominio("orcamento_negativo");
  }
  if (!Number.isSafeInteger(orcamentoCt)) throw new ErroDominio("parametro_invalido", "orçamento");
  if (!FORMATOS.includes(formato)) throw new ErroDominio("parametro_invalido", "formato");
  if (!Number.isSafeInteger(precoBaseCt) || precoBaseCt <= 0) {
    throw new ErroDominio("parametro_invalido", "preço base");
  }
  if (!Number.isInteger(maxDezenas) || maxDezenas < 6) {
    throw new ErroDominio("parametro_invalido", "maxDezenas");
  }
  if (maxJogos !== undefined && (!Number.isSafeInteger(maxJogos) || maxJogos < 0)) {
    throw new ErroDominio("parametro_invalido", "maxJogos");
  }
  const limite = maxJogos ?? Number.POSITIVE_INFINITY;
  const tamanhos: number[] = [];
  let resto = orcamentoCt;
  let cortado = false;
  const acrescentar = (n: number): boolean => {
    if (tamanhos.length >= limite) {
      cortado = true;
      return false;
    }
    tamanhos.push(n);
    resto -= custoJogo(n, precoBaseCt);
    return true;
  };

  if (formato === "equilibrado") {
    const metade = Math.floor(orcamentoCt / 2);
    const de8 = maxDezenas >= 8 ? Math.floor(metade / custoJogo(8, precoBaseCt)) : 0;
    const de7 = Math.floor(metade / custoJogo(7, precoBaseCt));
    const [n, q] = de8 >= 1 ? [8, de8] : [7, de7];
    for (let i = 0; i < q && acrescentar(n); i++);
  } else if (formato === "concentrado") {
    let grande = Math.floor((orcamentoCt * 3) / 4);
    for (let n = maxDezenas; n >= 7; n--) {
      const custo = custoJogo(n, precoBaseCt);
      if (custo <= grande) {
        if (!acrescentar(n)) break;
        grande -= custo;
      }
    }
  }
  const custo6 = custoJogo(6, precoBaseCt);
  while (resto >= custo6 && acrescentar(6));

  return {
    tamanhos,
    custoCt: orcamentoCt - resto,
    sobraCt: resto,
    motivoSobra: cortado && resto >= custo6 ? "capacidade_canal" : null,
  };
}
