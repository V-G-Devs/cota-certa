import { ErroDominio } from "./erros.ts";
import { gerarSurpresinha } from "./semente.ts";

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
    const de7 = maxDezenas >= 7 ? Math.floor(metade / custoJogo(7, precoBaseCt)) : 0;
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

export type ModoNumeros = "sugestoes" | "surpresinha" | "manual";

export type EntradaMontagem = {
  formato: Formato;
  modoNumeros: ModoNumeros;
  orcamentoCt: number;
  precoBaseCt: number;
  maxDezenas: number;
  maxJogos?: number;
  universo?: number;
  sementeHex: string;
  ranking: number[];
  jogosManuais: number[][];
};

export type JogoMontado = {
  ordem: number;
  dezenas: number[];
  custoCt: number;
  origem: "ranking" | "surpresinha" | "manual";
  contexto: string | null;
};

export type ViolacaoRepeticao = { ordemA: number; ordemB: number; comuns: number };

export type SituacaoMontagem =
  | "ok"
  | "orcamento_insuficiente"
  | "jogos_repetidos"
  | "orcamento_excedido"
  | "jogo_invalido";

export type ListaMontada = {
  algoritmo: "montagem-v1";
  formato: Formato;
  jogos: JogoMontado[];
  custoCt: number;
  sobraCt: number;
  motivoSobra: "capacidade_canal" | null;
  situacao: SituacaoMontagem;
  violacoes: ViolacaoRepeticao[];
  dezenasRankingUsadas: number;
};

const MAX_TENTATIVAS = 1000;
const MODOS: readonly ModoNumeros[] = ["sugestoes", "surpresinha", "manual"];

/** Quantas dezenas os dois jogos têm em comum. */
export function dezenasEmComum(a: number[], b: number[]): number {
  const conjunto = new Set(a);
  return b.filter((d) => conjunto.has(d)).length;
}

function dezenasValidas(dezenas: number[], universo: number): boolean {
  return dezenas.every((d) => Number.isInteger(d) && d >= 1 && d <= universo) &&
    new Set(dezenas).size === dezenas.length;
}

/**
 * Monta a lista (`montagem-v1`). Determinística: mesma entrada e semente, mesma lista (a
 * remontagem em `finalizar_conciliacao` usa a mesma semente). Dois jogos nunca têm 6 ou mais
 * dezenas em comum. O ranking chega já ordenado (F07) e não é reordenado aqui.
 * Contexto da surpresinha = `jogo-<ordem>-<tentativa>`, para refazer cada jogo com a semente.
 */
export async function montarJogos(entrada: EntradaMontagem): Promise<ListaMontada> {
  const universo = entrada.universo ?? 60;
  if (Number.isSafeInteger(entrada.orcamentoCt) && entrada.orcamentoCt < 0) {
    throw new ErroDominio("orcamento_negativo");
  }
  if (!MODOS.includes(entrada.modoNumeros)) throw new ErroDominio("parametro_invalido", "modo");
  if (!dezenasValidas(entrada.ranking, universo)) throw new ErroDominio("dezenas_invalidas");

  const vazia = (
    situacao: SituacaoMontagem,
    violacoes: ViolacaoRepeticao[] = [],
  ): ListaMontada => ({
    algoritmo: "montagem-v1",
    formato: entrada.formato,
    jogos: [],
    custoCt: 0,
    sobraCt: entrada.orcamentoCt,
    motivoSobra: null,
    situacao,
    violacoes,
    dezenasRankingUsadas: 0,
  });

  const jogos: JogoMontado[] = [];
  const semRepeticao = (dezenas: number[]) =>
    jogos.every((j) => dezenasEmComum(j.dezenas, dezenas) < 6);

  const sortear = async (ordem: number, n: number): Promise<JogoMontado> => {
    for (let t = 0; t < MAX_TENTATIVAS; t++) {
      const contexto = `jogo-${ordem}-${t}`;
      const [dezenas] = await gerarSurpresinha(entrada.sementeHex, contexto, 1, universo, n);
      if (semRepeticao(dezenas)) {
        return {
          ordem,
          dezenas,
          custoCt: custoJogo(n, entrada.precoBaseCt),
          origem: "surpresinha",
          contexto,
        };
      }
    }
    throw new ErroDominio("sem_combinacoes", `jogo ${ordem}`);
  };

  let motivoSobra: "capacidade_canal" | null = null;
  let dezenasRankingUsadas = 0;

  if (entrada.modoNumeros === "manual") {
    // Valida orçamento e parâmetros pela mesma porta da composição.
    comporFormato(
      entrada.formato,
      entrada.orcamentoCt,
      entrada.precoBaseCt,
      entrada.maxDezenas,
      entrada.maxJogos,
    );
    const manuais = entrada.jogosManuais.map((d) => [...d].sort((a, b) => a - b));
    const invalido = manuais.some((d) =>
      !dezenasValidas(d, universo) || d.length < 6 || d.length > entrada.maxDezenas
    );
    if (invalido) return vazia("jogo_invalido");
    const violacoes: ViolacaoRepeticao[] = [];
    for (let a = 0; a < manuais.length; a++) {
      for (let b = a + 1; b < manuais.length; b++) {
        const comuns = dezenasEmComum(manuais[a], manuais[b]);
        if (comuns >= 6) violacoes.push({ ordemA: a + 1, ordemB: b + 1, comuns });
      }
    }
    if (violacoes.length > 0) return vazia("jogos_repetidos", violacoes);
    const custoManual = manuais.reduce((s, d) => s + custoJogo(d.length, entrada.precoBaseCt), 0);
    if (custoManual > entrada.orcamentoCt) return vazia("orcamento_excedido");
    manuais.forEach((dezenas, i) =>
      jogos.push({
        ordem: i + 1,
        dezenas,
        custoCt: custoJogo(dezenas.length, entrada.precoBaseCt),
        origem: "manual",
        contexto: null,
      })
    );
    // Sobra completada com jogos de 6 da surpresinha (01 §8.1, reconciliação item 19).
    const limite = entrada.maxJogos ?? Number.POSITIVE_INFINITY;
    const custo6 = custoJogo(6, entrada.precoBaseCt);
    let resto = entrada.orcamentoCt - custoManual;
    while (resto >= custo6) {
      if (jogos.length >= limite) {
        motivoSobra = "capacidade_canal";
        break;
      }
      jogos.push(await sortear(jogos.length + 1, 6));
      resto -= custo6;
    }
  } else {
    const composicao = comporFormato(
      entrada.formato,
      entrada.orcamentoCt,
      entrada.precoBaseCt,
      entrada.maxDezenas,
      entrada.maxJogos,
    );
    motivoSobra = composicao.motivoSobra;
    const ranking = entrada.modoNumeros === "sugestoes" ? entrada.ranking : [];
    let proxima = 0;
    for (const [i, n] of composicao.tamanhos.entries()) {
      const ordem = i + 1;
      const fatia = ranking.slice(proxima, proxima + n).sort((a, b) => a - b);
      // Fatia inteira do ranking; se repetiria 6 dezenas de um jogo já aceito, vai à surpresinha.
      if (fatia.length === n && semRepeticao(fatia)) {
        proxima += n;
        dezenasRankingUsadas += n;
        jogos.push({
          ordem,
          dezenas: fatia,
          custoCt: custoJogo(n, entrada.precoBaseCt),
          origem: "ranking",
          contexto: null,
        });
      } else {
        jogos.push(await sortear(ordem, n));
      }
    }
  }

  if (jogos.length === 0) return { ...vazia("orcamento_insuficiente"), motivoSobra };
  const custoCt = jogos.reduce((s, j) => s + j.custoCt, 0);
  return {
    algoritmo: "montagem-v1",
    formato: entrada.formato,
    jogos,
    custoCt,
    sobraCt: entrada.orcamentoCt - custoCt,
    motivoSobra,
    situacao: "ok",
    violacoes: [],
    dezenasRankingUsadas,
  };
}
