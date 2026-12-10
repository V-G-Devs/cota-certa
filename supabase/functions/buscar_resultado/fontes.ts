// Leitores defensivos de fontes externas de resultado (F11.4).
// A API da Caixa não é documentada: qualquer forma inesperada devolve null (nunca grava lixo).

export type FaixaNome = "sena" | "quina" | "quadra";

export type FaixaResultado = {
  ganhadores: number;
  valor_ct: number | null;
  base: "bruto";
};

export type FaixasResultado = Partial<Record<FaixaNome, FaixaResultado>>;

export type ResultadoFonte = {
  concurso: number;
  dezenas: number[];
  faixas: FaixasResultado;
  bruto: string;
};

export type DecisaoResultado =
  | { acao: "propor"; origem: "api_caixa" | "api_comunitaria"; resultado: ResultadoFonte }
  | { acao: "alertar"; motivo: "fontes_divergentes" | "sem_resultado_api" };

/** Converte reais em centavos inteiros via texto, sem multiplicação por 100 em float. */
export function reaisParaCentavos(valor: number | string): number {
  let texto: string;
  if (typeof valor === "number") {
    if (!Number.isFinite(valor) || valor < 0) {
      throw new Error("valor_invalido");
    }
    texto = valor.toFixed(2);
  } else if (typeof valor === "string") {
    const limpo = valor.trim();
    if (!/^\d+(\.\d+)?$/.test(limpo)) {
      throw new Error("valor_invalido");
    }
    const [inteira, frac = ""] = limpo.split(".");
    if (frac.length > 2) {
      const arred = Number(limpo).toFixed(2);
      texto = arred;
    } else {
      texto = `${inteira}.${frac.padEnd(2, "0")}`;
    }
  } else {
    throw new Error("valor_invalido");
  }

  const digitos = texto.replace(".", "");
  const centavos = Number(digitos);
  if (!Number.isSafeInteger(centavos) || centavos < 0) {
    throw new Error("valor_invalido");
  }
  return centavos;
}

function ehObjeto(v: unknown): v is Record<string, unknown> {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

function lerInteiroNaoNegativo(v: unknown): number | null {
  if (typeof v === "number") {
    return Number.isSafeInteger(v) && v >= 0 ? v : null;
  }
  if (typeof v === "string" && /^\d+$/.test(v.trim())) {
    const n = Number(v.trim());
    return Number.isSafeInteger(n) && n >= 0 ? n : null;
  }
  return null;
}

function normalizarDezenas(lista: unknown): number[] | null {
  if (!Array.isArray(lista) || lista.length !== 6) return null;
  const vistas = new Set<number>();
  const dezenas: number[] = [];
  for (const item of lista) {
    let n: number;
    if (typeof item === "number") {
      if (!Number.isInteger(item)) return null;
      n = item;
    } else if (typeof item === "string" && /^\d{1,2}$/.test(item.trim())) {
      n = Number(item.trim());
    } else {
      return null;
    }
    if (n < 1 || n > 60 || vistas.has(n)) return null;
    vistas.add(n);
    dezenas.push(n);
  }
  dezenas.sort((a, b) => a - b);
  return dezenas;
}

function nomeFaixa(valor: unknown): FaixaNome | null {
  if (valor === 1 || valor === "1") return "sena";
  if (valor === 2 || valor === "2") return "quina";
  if (valor === 3 || valor === "3") return "quadra";
  if (typeof valor === "string") {
    const lower = valor.trim().toLowerCase();
    if (lower === "sena" || lower === "6 acertos") return "sena";
    if (lower === "quina" || lower === "5 acertos") return "quina";
    if (lower === "quadra" || lower === "4 acertos") return "quadra";
  }
  return null;
}

function lerValorCentavos(valor: unknown): number | null | undefined {
  if (valor === null || valor === undefined) return null;
  if (typeof valor !== "number" && typeof valor !== "string") return undefined;
  try {
    return reaisParaCentavos(valor);
  } catch {
    return undefined;
  }
}

export function lerCaixa(json: unknown, concurso: number): ResultadoFonte | null {
  if (!ehObjeto(json)) return null;
  const numero = lerInteiroNaoNegativo(json.numero);
  if (numero === null || numero !== concurso) return null;

  const dezenas = normalizarDezenas(json.listaDezenas);
  if (!dezenas) return null;

  const faixas: FaixasResultado = {};
  if (json.listaRateioPremio !== undefined && json.listaRateioPremio !== null) {
    if (!Array.isArray(json.listaRateioPremio)) return null;
    for (const item of json.listaRateioPremio) {
      if (!ehObjeto(item)) return null;
      const nome = nomeFaixa(item.faixa);
      if (!nome) continue;
      const ganhadores = lerInteiroNaoNegativo(item.numeroDeGanhadores);
      const valorCt = lerValorCentavos(item.valorPremio);
      if (ganhadores === null || valorCt === undefined) return null;
      faixas[nome] = { ganhadores, valor_ct: valorCt, base: "bruto" };
    }
  }

  return {
    concurso,
    dezenas,
    faixas,
    bruto: JSON.stringify(json),
  };
}

export function lerComunitaria(json: unknown, concurso: number): ResultadoFonte | null {
  if (!ehObjeto(json)) return null;
  const numero = lerInteiroNaoNegativo(json.concurso);
  if (numero === null || numero !== concurso) return null;

  const dezenas = normalizarDezenas(json.dezenas);
  if (!dezenas) return null;

  const faixas: FaixasResultado = {};
  if (json.premiacoes !== undefined && json.premiacoes !== null) {
    if (!Array.isArray(json.premiacoes)) return null;
    for (const item of json.premiacoes) {
      if (!ehObjeto(item)) return null;
      const nome = nomeFaixa(item.faixa ?? item.descricao);
      if (!nome) continue;
      const ganhadores = lerInteiroNaoNegativo(item.ganhadores);
      const valorCt = lerValorCentavos(item.valorPremio);
      if (ganhadores === null || valorCt === undefined) return null;
      faixas[nome] = { ganhadores, valor_ct: valorCt, base: "bruto" };
    }
  }

  return {
    concurso,
    dezenas,
    faixas,
    bruto: JSON.stringify(json),
  };
}

export async function buscarFonte(
  url: string,
  timeoutMs = 8000,
  fetchFn: typeof fetch = fetch,
  cabecalhos: Record<string, string> = {},
): Promise<unknown | null> {
  if (!url) return null;
  try {
    const resp = await fetchFn(url, {
      headers: { ...cabecalhos, Accept: "application/json" },
      signal: AbortSignal.timeout(timeoutMs),
    });
    if (!resp.ok) return null;
    return await resp.json();
  } catch {
    return null;
  }
}

function mesmasDezenas(a: number[], b: number[]): boolean {
  if (a.length !== b.length) return false;
  for (let i = 0; i < a.length; i++) {
    if (a[i] !== b[i]) return false;
  }
  return true;
}

export function decidir(
  caixa: ResultadoFonte | null,
  comunitaria: ResultadoFonte | null,
): DecisaoResultado {
  if (caixa && comunitaria) {
    if (mesmasDezenas(caixa.dezenas, comunitaria.dezenas)) {
      return { acao: "propor", origem: "api_caixa", resultado: caixa };
    }
    return { acao: "alertar", motivo: "fontes_divergentes" };
  }
  if (caixa) {
    return { acao: "propor", origem: "api_caixa", resultado: caixa };
  }
  if (comunitaria) {
    return { acao: "propor", origem: "api_comunitaria", resultado: comunitaria };
  }
  return { acao: "alertar", motivo: "sem_resultado_api" };
}
