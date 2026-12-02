import { canonicalizar } from "./jcs.ts";
import { sha256Hex } from "./hash.ts";
import { ErroDominio } from "./erros.ts";
import { VERSOES } from "./versao.ts";

export type JogoParaSelo = { ordem: number; dezenas: number[]; custoCt: number };
export type ListaParaSelo = {
  bolaoId: string;
  concurso: number;
  configVersao: number;
  formato: string;
  seladaEm: string;
  jogos: JogoParaSelo[];
};
export type SeloCalculado = {
  versao: "v1";
  canonico: string;
  hashHex: string;
  codigoPublico: string;
};

const FORMATO_UTC = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/;

/**
 * Selo `lista-v1` (01 §8.2) para verificação. O selo oficial é calculado no banco
 * (`selar_lista`, F08); este cálculo tem de dar o mesmo vetor `C028-3EBE`.
 */
export async function calcularSelo(lista: ListaParaSelo): Promise<SeloCalculado> {
  if (!FORMATO_UTC.test(lista.seladaEm)) throw new ErroDominio("data_invalida", lista.seladaEm);
  if (lista.jogos.length === 0) throw new ErroDominio("lista_invalida", "sem jogos");
  const ordens = new Set<number>();
  const jogos = lista.jogos.map((j) => {
    if (ordens.has(j.ordem)) throw new ErroDominio("lista_invalida", "ordem repetida");
    ordens.add(j.ordem);
    if (!Number.isSafeInteger(j.custoCt)) throw new ErroDominio("lista_invalida", "custo");
    const dezenas = [...j.dezenas].sort((a, b) => a - b);
    const validas = dezenas.every((d, i) =>
      Number.isInteger(d) && d >= 1 && d <= 60 && (i === 0 || d !== dezenas[i - 1])
    );
    if (!validas) throw new ErroDominio("lista_invalida", "dezenas");
    return { custo_ct: j.custoCt, dezenas, ordem: j.ordem };
  });
  const canonico = canonicalizar({
    bolao_id: lista.bolaoId.toLowerCase(),
    concurso: lista.concurso,
    config_versao: lista.configVersao,
    formato: lista.formato,
    jogos,
    selada_em: lista.seladaEm,
    v: VERSOES.lista,
  });
  const hashHex = await sha256Hex(canonico);
  const codigoPublico = `${hashHex.slice(0, 4)}-${hashHex.slice(4, 8)}`.toUpperCase();
  return { versao: "v1", canonico, hashHex, codigoPublico };
}

/** Instante em UTC no formato do selo, `AAAA-MM-DDThh:mm:ssZ` (milissegundos descartados). */
export function paraUtcSelo(instante: Date): string {
  if (Number.isNaN(instante.getTime())) throw new ErroDominio("data_invalida");
  return instante.toISOString().slice(0, 19) + "Z";
}
