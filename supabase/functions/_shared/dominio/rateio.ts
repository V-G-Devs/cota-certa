import { distribuirMaiorRestoDetalhado } from "./maior_resto.ts";
import { ErroDominio } from "./erros.ts";

/** Cota elegível ao prêmio; `titularId` é o titular no momento do sorteio (D-13.30). */
export type CotaRateio = { numero: number; peso: number; titularId: string };

export type RateioCalculado = {
  estimativa: boolean;
  brutoCt: number | null;
  irCt: number | null;
  liquidoCt: number;
  parcelas: { numero: number; valorCt: number; ordemResto: number }[];
  porTitular: { titularId: string; valorCt: number }[];
};

function ratear(liquidoCt: number, cotas: CotaRateio[]) {
  if (cotas.length === 0) throw new ErroDominio("sem_cotas_elegiveis");
  const ordenadas = [...cotas].sort((a, b) => a.numero - b.numero);
  const { valores, ordemResto } = distribuirMaiorRestoDetalhado(
    liquidoCt,
    ordenadas.map((c) => c.peso),
    ordenadas.map((c) => c.numero),
  );
  const parcelas = ordenadas.map((c, i) => ({
    numero: c.numero,
    valorCt: valores[i],
    ordemResto: ordemResto[i],
  }));
  const somas = new Map<string, number>();
  ordenadas.forEach((c, i) => somas.set(c.titularId, (somas.get(c.titularId) ?? 0) + valores[i]));
  const porTitular = [...somas.keys()]
    .sort((a, b) => (a < b ? -1 : a > b ? 1 : 0))
    .map((titularId) => ({ titularId, valorCt: somas.get(titularId)! }));
  return { parcelas, porTitular };
}

/**
 * Estimativa para exibição (G03, rótulo "estimativa", D-13.25): IR = floor(bruto × alíquota /
 * 10000) em BigInt, truncado nos centavos. Fonte que já publica líquido: alíquota 0.
 */
export function estimarRateio(
  brutoCt: number,
  aliquotaBp: number,
  cotas: CotaRateio[],
): RateioCalculado {
  if (!Number.isSafeInteger(brutoCt) || brutoCt < 0) throw new ErroDominio("total_invalido");
  if (!Number.isInteger(aliquotaBp) || aliquotaBp < 0 || aliquotaBp > 10000) {
    throw new ErroDominio("aliquota_invalida");
  }
  if (cotas.length === 0) throw new ErroDominio("sem_cotas_elegiveis");
  const irCt = Number((BigInt(brutoCt) * BigInt(aliquotaBp)) / 10000n);
  const liquidoCt = brutoCt - irCt;
  return { estimativa: true, brutoCt, irCt, liquidoCt, ...ratear(liquidoCt, cotas) };
}

/** Rateio pelo líquido informado (base de `confirmar_rateio`, F12). */
export function ratearLiquido(liquidoCt: number, cotas: CotaRateio[]): RateioCalculado {
  if (!Number.isSafeInteger(liquidoCt) || liquidoCt < 0) throw new ErroDominio("total_invalido");
  return { estimativa: false, brutoCt: null, irCt: null, liquidoCt, ...ratear(liquidoCt, cotas) };
}
