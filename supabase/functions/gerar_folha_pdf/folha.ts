import { PageSizes, PDFDocument, type PDFFont, rgb, StandardFonts } from "npm:pdf-lib@1.17.1";
import QRCode from "npm:qrcode@1.5.4";

export interface FolhaRegistro {
  bolao_id: string;
  codigo_publico: string;
  nome_bolao: string;
  organizador_nome: string;
  concurso: number;
  fuso: string;
  selada_em: string;
  esperado_ct: number;
  jogos: { ordem: number; dezenas: number[]; volante: number; custo_ct: number }[];
}

export interface PaginaFolha {
  numero: number;
  total: number;
  linhas: { ordem: number; dezenas: string; volante: number }[];
}

export function montarFolha(dados: FolhaRegistro, linhasPorPagina = 22): PaginaFolha[] {
  if (!Number.isInteger(linhasPorPagina) || linhasPorPagina < 1) {
    throw new RangeError("Informe uma quantidade positiva de linhas");
  }
  const total = Math.max(1, Math.ceil(dados.jogos.length / linhasPorPagina));
  return Array.from({ length: total }, (_, i) => ({
    numero: i + 1,
    total,
    linhas: dados.jogos.slice(i * linhasPorPagina, (i + 1) * linhasPorPagina).map((jogo) => ({
      ordem: jogo.ordem,
      dezenas: jogo.dezenas.map((dezena) => String(dezena).padStart(2, "0")).join(" "),
      volante: jogo.volante,
    })),
  }));
}

/** Largura da coluna Dezenas (x = 91 até antes da coluna Volante, x = 341). */
export const LARGURA_DEZENAS = 240;

/**
 * Tamanho da fonte das dezenas: 13 pt no jogo simples; jogos de até 15 dezenas encolhem até caber
 * na coluna, sem invadir Volante (nunca abaixo de 8 pt).
 */
export function tamanhoDezenas(texto: string, fonte: PDFFont, base = 13): number {
  const largura = fonte.widthOfTextAtSize(texto, base);
  if (largura <= LARGURA_DEZENAS) return base;
  return Math.max(8, Math.floor((base * LARGURA_DEZENAS / largura) * 10) / 10);
}

function dinheiro(ct: number): string {
  const reais = Math.trunc(ct / 100).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ".");
  return `R$ ${reais},${(ct % 100).toString().padStart(2, "0")}`;
}

export function textoTotalEsperado(dados: FolhaRegistro): string {
  const total = dinheiro(dados.esperado_ct);
  const unitario = dados.jogos[0]?.custo_ct;
  return unitario !== undefined && dados.jogos.every((jogo) => jogo.custo_ct === unitario)
    ? `${total} = ${dados.jogos.length} x ${dinheiro(unitario)}`
    : total;
}

function textoHelvetica(valor: string, fonte: PDFFont): string {
  const caracteres = new Set(fonte.getCharacterSet());
  return [...valor.normalize("NFC").replace(/\s+/g, " ")].map((letra) =>
    caracteres.has(letra.codePointAt(0)!) ? letra : "?"
  ).join("");
}

export async function gerarPdf(dados: FolhaRegistro, urlChecklist: string): Promise<Uint8Array> {
  const pdf = await PDFDocument.create();
  pdf.setTitle(`Folha da lotérica — ${dados.codigo_publico}`);
  pdf.setSubject("Checklist dos jogos selados");
  const fonte = await pdf.embedFont(StandardFonts.Helvetica);
  const negrito = await pdf.embedFont(StandardFonts.HelveticaBold);
  const qr = await pdf.embedPng(await QRCode.toDataURL(urlChecklist));
  const dataSelo = new Intl.DateTimeFormat("pt-BR", {
    timeZone: dados.fuso,
    dateStyle: "short",
  }).format(new Date(dados.selada_em));
  const nomeBolao = textoHelvetica(dados.nome_bolao, negrito);
  const nomeOrganizador = textoHelvetica(dados.organizador_nome, fonte);
  const preto = rgb(0.12, 0.16, 0.15);
  const linha = rgb(0.78, 0.81, 0.79);

  for (const dadosPagina of montarFolha(dados)) {
    const pagina = pdf.addPage(PageSizes.A4);
    const escrever = (texto: string, x: number, y: number, size = 11, font = fonte) =>
      pagina.drawText(texto, { x, y, size, font, color: preto });

    escrever("Folha da lotérica", 42, 792, 26, negrito);
    escrever(nomeBolao, 42, 763, 16, negrito);
    escrever(`Organizador: ${nomeOrganizador}`, 42, 741);
    escrever(
      `Concurso ${dados.concurso}  |  Selo de ${dataSelo}  |  Código ${dados.codigo_publico}`,
      42,
      722,
    );
    escrever("1. Confira as dezenas de cada jogo antes de entregar o volante.", 42, 697);
    escrever("2. Compare as dezenas com o bilhete emitido pela lotérica.", 42, 681);
    escrever("3. Marque os jogos registrados e anote o número do bilhete.", 42, 665);

    pagina.drawRectangle({ x: 42, y: 630, width: 511, height: 23, color: rgb(0.91, 0.94, 0.92) });
    escrever("Nº", 52, 638, 10, negrito);
    escrever("Dezenas", 91, 638, 10, negrito);
    escrever("Volante", 341, 638, 10, negrito);
    escrever("Reg.", 404, 638, 10, negrito);
    escrever("Nº no bilhete", 461, 638, 10, negrito);

    for (const [indice, jogo] of dadosPagina.linhas.entries()) {
      const y = 613 - 22 * indice;
      escrever(String(jogo.ordem), 52, y, 11, negrito);
      escrever(jogo.dezenas, 91, y, tamanhoDezenas(jogo.dezenas, negrito), negrito);
      escrever(String(jogo.volante), 349, y);
      pagina.drawRectangle({
        x: 407,
        y: y - 1,
        width: 11,
        height: 11,
        borderColor: preto,
        borderWidth: 0.6,
      });
      pagina.drawLine({
        start: { x: 42, y: y - 6 },
        end: { x: 553, y: y - 6 },
        color: linha,
        thickness: 0.6,
      });
    }

    escrever(`Total esperado: ${textoTotalEsperado(dados)}`, 42, 119, 12, negrito);
    pagina.drawImage(qr, { x: 42, y: 34, width: 70, height: 70 });
    escrever("Abra o checklist no app", 125, 76);
    escrever(`Página ${dadosPagina.numero} de ${dadosPagina.total}`, 465, 42);
  }
  return await pdf.save();
}

interface Dependencias {
  urlPublica: string;
  lerFolha: (bolaoId: string, authorization: string) => Promise<{
    data: FolhaRegistro | null;
    error: { message: string; code?: string } | null;
  }>;
}

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, x-client-info",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
  "Access-Control-Expose-Headers": "Content-Disposition",
};

function erro(status: number, codigo: string): Response {
  return Response.json({ codigo }, { status, headers: cors });
}

export async function tratarGerarFolhaPdf(req: Request, deps: Dependencias): Promise<Response> {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (req.method !== "GET") return erro(405, "metodo_invalido");
  const authorization = req.headers.get("Authorization");
  if (!authorization || !/^Bearer \S+$/i.test(authorization)) return erro(403, "nao_autenticado");
  const bolaoId = new URL(req.url).searchParams.get("bolao_id");
  if (!bolaoId || !/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(bolaoId)) {
    return erro(400, "bolao_inexistente");
  }

  try {
    const { data, error } = await deps.lerFolha(bolaoId, authorization);
    if (error) {
      if (error.message === "sem_permissao" || error.message === "nao_autenticado") {
        return erro(403, error.message);
      }
      if (error.code === "PGRST301" || error.code === "42501") return erro(403, "nao_autenticado");
      if (error.message === "lista_nao_selada" || error.message === "config_indisponivel") {
        return erro(409, error.message);
      }
      return erro(500, "erro_inesperado");
    }
    if (!data) return erro(409, "lista_nao_selada");

    const url = new URL(`/bolao/${bolaoId}/registro/volante`, deps.urlPublica);
    const bytes = await gerarPdf(data, url.href);
    const codigo = /^[0-9a-f]{4}-[0-9a-f]{4}$/i.test(data.codigo_publico)
      ? data.codigo_publico
      : bolaoId;
    return new Response(new Uint8Array(bytes), {
      headers: {
        ...cors,
        "Content-Type": "application/pdf",
        "Content-Disposition": `attachment; filename="folha-${codigo}.pdf"`,
        "Cache-Control": "private, no-store",
      },
    });
  } catch {
    return erro(500, "erro_inesperado");
  }
}
