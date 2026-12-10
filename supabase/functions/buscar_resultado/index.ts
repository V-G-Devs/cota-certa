// Edge de serviço `buscar_resultado` (F11.4): busca resultado nas APIs externa e de reserva,
// valida o formato sem gravar lixo, e chama `interno.propor_resultado` ou `interno.alertar_equipe_resultado`.
import { sha256Hex } from "../_shared/dominio/hash.ts";
import { comBanco, type Sql } from "../_shared/infra/banco.ts";
import { buscarFonte, decidir, type FaixasResultado, lerCaixa, lerComunitaria } from "./fontes.ts";

export type PedidoBusca = {
  concurso_id: string;
  concurso_numero: number;
  alertar_sem_resultado?: boolean;
};

export type ArgsPropor = {
  concursoId: string;
  origem: "api_caixa" | "api_comunitaria";
  dezenas: number[];
  faixas: FaixasResultado;
  fonteHashHex: string;
};

export type DepsBuscar = {
  tokenTarefas: string;
  /** Enviada só na chamada da CAIXA (proxy da borda, PGX-477); nunca à fonte comunitária. */
  chaveProxyCaixa?: string;
  urlCaixa: string;
  urlComunitaria: string;
  fetchFn?: typeof fetch;
  timeoutMs?: number;
  propor(args: ArgsPropor): Promise<string>;
  alertar(concursoId: string, motivo: "fontes_divergentes" | "sem_resultado_api"): Promise<void>;
};

function tokenIgual(a: string, b: string): boolean {
  const enc = new TextEncoder();
  const ba = enc.encode(a);
  const bb = enc.encode(b);
  const tamanho = Math.max(ba.length, bb.length);
  let diff = ba.length ^ bb.length;
  for (let i = 0; i < tamanho; i++) {
    diff |= (ba[i] ?? 0) ^ (bb[i] ?? 0);
  }
  return diff === 0;
}

function jsonResposta(status: number, corpo: unknown): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

function preencherUrl(modelo: string, concurso: number): string {
  if (!modelo) return "";
  return modelo.replaceAll("{concurso}", String(concurso));
}

export function criarHandler(deps: DepsBuscar): (req: Request) => Promise<Response> {
  const fetchFn = deps.fetchFn ?? fetch;
  const timeoutMs = deps.timeoutMs ?? 8000;

  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") {
      return jsonResposta(405, { codigo: "metodo_nao_permitido" });
    }

    const auth = req.headers.get("Authorization") ?? "";
    const recebido = auth.startsWith("Bearer ") ? auth.slice(7) : "";
    if (!deps.tokenTarefas || !recebido || !tokenIgual(recebido, deps.tokenTarefas)) {
      return jsonResposta(401, { codigo: "nao_autorizado" });
    }

    let corpo: Partial<PedidoBusca>;
    try {
      corpo = await req.json();
    } catch {
      return jsonResposta(400, { codigo: "corpo_invalido" });
    }

    if (
      typeof corpo.concurso_id !== "string" ||
      !corpo.concurso_id ||
      typeof corpo.concurso_numero !== "number" ||
      !Number.isInteger(corpo.concurso_numero) ||
      corpo.concurso_numero < 0
    ) {
      return jsonResposta(400, { codigo: "campo_invalido" });
    }

    try {
      const urlC = preencherUrl(deps.urlCaixa, corpo.concurso_numero);
      const urlR = preencherUrl(deps.urlComunitaria, corpo.concurso_numero);

      const [jsonCaixa, jsonComunitaria] = await Promise.all([
        buscarFonte(
          urlC,
          timeoutMs,
          fetchFn,
          deps.chaveProxyCaixa ? { "x-cota-chave-proxy": deps.chaveProxyCaixa } : {},
        ),
        buscarFonte(urlR, timeoutMs, fetchFn),
      ]);

      const caixa = jsonCaixa !== null ? lerCaixa(jsonCaixa, corpo.concurso_numero) : null;
      const comunitaria = jsonComunitaria !== null
        ? lerComunitaria(jsonComunitaria, corpo.concurso_numero)
        : null;

      const decisao = decidir(caixa, comunitaria);

      if (decisao.acao === "propor") {
        const fonteHashHex = await sha256Hex(decisao.resultado.bruto);
        const resultadoId = await deps.propor({
          concursoId: corpo.concurso_id,
          origem: decisao.origem,
          dezenas: decisao.resultado.dezenas,
          faixas: decisao.resultado.faixas,
          fonteHashHex,
        });
        return jsonResposta(200, {
          acao: "propor",
          origem: decisao.origem,
          resultado_id: resultadoId,
        });
      }

      if (
        decisao.motivo === "fontes_divergentes" ||
        (decisao.motivo === "sem_resultado_api" && corpo.alertar_sem_resultado === true)
      ) {
        await deps.alertar(corpo.concurso_id, decisao.motivo);
      }

      return jsonResposta(200, {
        acao: "alertar",
        motivo: decisao.motivo,
      });
    } catch {
      return jsonResposta(500, { codigo: "erro_interno" });
    }
  };
}

if (import.meta.main) {
  const tokenTarefas = Deno.env.get("TOKEN_TAREFAS") ?? Deno.env.get("TOKEN_SERVICO") ?? "";
  const urlCaixa = Deno.env.get("RESULTADO_URL_CAIXA") ?? "";
  const urlComunitaria = Deno.env.get("RESULTADO_URL_COMUNITARIA") ?? "";

  Deno.serve(
    criarHandler({
      tokenTarefas,
      chaveProxyCaixa: Deno.env.get("CHAVE_PROXY_CAIXA") ?? "",
      urlCaixa,
      urlComunitaria,
      propor: (args) =>
        comBanco((sql) =>
          sql.begin(async (tx) => {
            await tx`select set_config('request.jwt.claims', '{"role":"service_role"}', true)`;
            const faixasJson = sql.json(args.faixas as unknown as Parameters<Sql["json"]>[0]);
            const rows = await tx<{ id: string }[]>`
              select (interno.propor_resultado(
                ${args.concursoId}::uuid,
                ${args.origem}::text,
                ${args.dezenas}::smallint[],
                ${faixasJson},
                decode(${args.fonteHashHex}::text, 'hex')
              )).id as id
            `;
            return rows[0].id;
          })
        ),
      alertar: (concursoId, motivo) =>
        comBanco((sql) =>
          sql.begin(async (tx) => {
            await tx`select set_config('request.jwt.claims', '{"role":"service_role"}', true)`;
            await tx`
              select interno.alertar_equipe_resultado(${concursoId}::uuid, ${motivo}::text)
            `;
          })
        ),
    }),
  );
}
