import { type Formato, montarJogos } from "../_shared/dominio/montagem.ts";

export type ParametrosSimulacao = {
  cotaCt: number;
  totalCotas: number;
  ocupacaoPct: number;
  precoBaseCt: number;
  formato: Formato;
  maxDezenas: number;
};

export type ResumoSimulacao = {
  arrecadacaoCt: number;
  jogos: number;
  porTamanho: Record<string, number>;
  custoCt: number;
  sobraCt: number;
  suficiente: boolean;
};

/**
 * Quantos jogos o bolão compra (B02/B05). Orçamento = cotas ocupadas (arredondado para baixo) ×
 * valor da cota. Usa a montagem real (`montagem-v1`) com semente zero: só contagens e custos importam.
 */
export async function simularJogos(p: ParametrosSimulacao): Promise<ResumoSimulacao> {
  if (!Number.isInteger(p.ocupacaoPct) || p.ocupacaoPct < 1 || p.ocupacaoPct > 100) {
    throw new Error("ocupacao_invalida");
  }
  if (!Number.isSafeInteger(p.cotaCt) || p.cotaCt <= 0) throw new Error("cota_invalida");
  if (!Number.isSafeInteger(p.totalCotas) || p.totalCotas <= 0) {
    throw new Error("total_cotas_invalido");
  }
  const orcamentoCt = Math.floor((p.totalCotas * p.ocupacaoPct) / 100) * p.cotaCt;
  const lista = await montarJogos({
    formato: p.formato,
    modoNumeros: "surpresinha",
    orcamentoCt,
    precoBaseCt: p.precoBaseCt,
    maxDezenas: p.maxDezenas,
    sementeHex: "00".repeat(32),
    ranking: [],
    jogosManuais: [],
  });
  const porTamanho: Record<string, number> = {};
  for (const j of lista.jogos) {
    const n = String(j.dezenas.length);
    porTamanho[n] = (porTamanho[n] ?? 0) + 1;
  }
  return {
    arrecadacaoCt: orcamentoCt,
    jogos: lista.jogos.length,
    porTamanho,
    custoCt: lista.custoCt,
    sobraCt: lista.sobraCt,
    suficiente: lista.jogos.length > 0,
  };
}
