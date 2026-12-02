import { combinacoes } from "./montagem.ts";
import { ErroDominio } from "./erros.ts";

export type Contagens = { sena: number; quina: number; quadra: number };
export type Faixa = "sena" | "quina" | "quadra";
export type JogoSelado = { ordem: number; dezenas: number[]; registrado: boolean };
export type ConferenciaJogo = {
  ordem: number;
  acertos: number;
  contagens: Contagens;
  valeParaPremio: boolean;
};
export type ConferenciaLista = {
  jogos: ConferenciaJogo[];
  totais: Contagens;
  teriaAcertado: Contagens;
};

/** Quantidade de apostas simples premiadas por faixa num jogo de `n` dezenas com `k` acertos. */
export function contagensPorFaixa(n: number, k: number): Contagens {
  if (!Number.isInteger(n) || !Number.isInteger(k) || n < 6 || k < 0 || k > 6 || k > n) {
    throw new ErroDominio("parametro_invalido");
  }
  const q = (j: number) => combinacoes(k, j) * combinacoes(n - k, 6 - j);
  return { sena: q(6), quina: q(5), quadra: q(4) };
}

function validas(dezenas: number[]): boolean {
  return dezenas.every((d) => Number.isInteger(d) && d >= 1 && d <= 60) &&
    new Set(dezenas).size === dezenas.length;
}

function exigirSorteadas(sorteadas: number[]): void {
  if (sorteadas.length !== 6 || !validas(sorteadas)) {
    throw new ErroDominio("dezenas_invalidas", "sorteadas");
  }
}

function acertosDe(
  dezenas: number[],
  sorteadas: number[],
): { acertos: number; contagens: Contagens } {
  if (dezenas.length < 6 || !validas(dezenas)) throw new ErroDominio("dezenas_invalidas", "jogo");
  const s = new Set(sorteadas);
  const acertos = dezenas.filter((d) => s.has(d)).length;
  return { acertos, contagens: contagensPorFaixa(dezenas.length, acertos) };
}

/** Acertos de um jogo e a maior faixa premiada (01 §8.3). */
export function conferirJogo(
  dezenas: number[],
  sorteadas: number[],
): { acertos: number; faixa: Faixa | null } {
  exigirSorteadas(sorteadas);
  const { acertos, contagens } = acertosDe(dezenas, sorteadas);
  const faixa: Faixa | null = contagens.sena > 0
    ? "sena"
    : contagens.quina > 0
    ? "quina"
    : contagens.quadra > 0
    ? "quadra"
    : null;
  return { acertos, faixa };
}

/**
 * Confere a lista. `totais` soma só os jogos registrados; os não registrados vão para
 * `teriaAcertado` (contribuição financeira zero, D-05).
 */
export function conferirLista(jogos: JogoSelado[], sorteadas: number[]): ConferenciaLista {
  exigirSorteadas(sorteadas);
  const totais: Contagens = { sena: 0, quina: 0, quadra: 0 };
  const teriaAcertado: Contagens = { sena: 0, quina: 0, quadra: 0 };
  const conferidos = jogos.map((j): ConferenciaJogo => {
    const { acertos, contagens } = acertosDe(j.dezenas, sorteadas);
    const alvo = j.registrado ? totais : teriaAcertado;
    alvo.sena += contagens.sena;
    alvo.quina += contagens.quina;
    alvo.quadra += contagens.quadra;
    return { ordem: j.ordem, acertos, contagens, valeParaPremio: j.registrado };
  });
  return { jogos: conferidos, totais, teriaAcertado };
}
