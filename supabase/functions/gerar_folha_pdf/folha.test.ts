import { assert, assertEquals } from "jsr:@std/assert@1";
import { PDFDocument, StandardFonts } from "npm:pdf-lib@1.17.1";
import {
  type FolhaRegistro,
  gerarPdf,
  LARGURA_DEZENAS,
  montarFolha,
  tamanhoDezenas,
  textoTotalEsperado,
  tratarGerarFolhaPdf,
} from "./folha.ts";

const bolaoId = "0d5f6a65-f05c-4a82-a045-787f62c03648";
const checklist = `https://app.local/bolao/${bolaoId}/registro/volante`;

function folha150(): FolhaRegistro {
  return {
    bolao_id: bolaoId,
    codigo_publico: "A1B2-C3D4",
    nome_bolao: "Turma da Virada",
    organizador_nome: "João",
    concurso: 0,
    fuso: "America/Sao_Paulo",
    selada_em: "2026-12-31T01:04:00Z",
    esperado_ct: 90000,
    jogos: Array.from({ length: 150 }, (_, i) => ({
      ordem: i + 1,
      dezenas: [4, 10, 17, 29, 44, 55],
      volante: Math.floor(i / 3) + 1,
      custo_ct: 600,
    })),
  };
}

Deno.test("150 jogos ocupam sete páginas de 22 linhas", () => {
  const paginas = montarFolha(folha150());
  assertEquals(paginas.length, 7);
  assertEquals(paginas[0].total, 7);
  assertEquals(paginas[6].linhas.length, 18);
  assertEquals(paginas[0].linhas[4], { ordem: 5, dezenas: "04 10 17 29 44 55", volante: 2 });
});

Deno.test("total discrimina o preço unitário apenas se os custos forem iguais", () => {
  const folha = folha150();
  assertEquals(textoTotalEsperado(folha), "R$ 900,00 = 150 x R$ 6,00");
  folha.jogos[0].custo_ct = 4200;
  folha.esperado_ct = 93600;
  assertEquals(textoTotalEsperado(folha), "R$ 936,00");
});

Deno.test("PDF válido em A4, com sete páginas e código do selo", async () => {
  const bytes = await gerarPdf(folha150(), checklist);
  assertEquals(new TextDecoder().decode(bytes.slice(0, 5)), "%PDF-");
  const pdf = await PDFDocument.load(bytes);
  assertEquals(pdf.getPageCount(), 7);
  assertEquals(Math.round(pdf.getPage(0).getWidth()), 595);
  assertEquals(Math.round(pdf.getPage(0).getHeight()), 842);
  assertEquals(pdf.getTitle(), "Folha da lotérica — A1B2-C3D4");
});

Deno.test("handler encaminha o JWT, recusa acesso e entrega o PDF quando autorizado", async () => {
  const url = `http://localhost/gerar_folha_pdf?bolao_id=${bolaoId}`;
  const pedido = new Request(url, { headers: { Authorization: "Bearer jwt-de-teste" } });
  const negado = await tratarGerarFolhaPdf(pedido, {
    urlPublica: "https://app.local",
    lerFolha: (id, authorization) => {
      assertEquals(id, bolaoId);
      assertEquals(authorization, "Bearer jwt-de-teste");
      return Promise.resolve({ data: null, error: { message: "sem_permissao" } });
    },
  });
  assertEquals(negado.status, 403);
  assertEquals(await negado.json(), { codigo: "sem_permissao" });

  const permitido = await tratarGerarFolhaPdf(pedido, {
    urlPublica: "https://app.local",
    lerFolha: () => Promise.resolve({ data: folha150(), error: null }),
  });
  assertEquals(permitido.status, 200);
  assertEquals(permitido.headers.get("Content-Type"), "application/pdf");
  assertEquals(
    permitido.headers.get("Content-Disposition"),
    'attachment; filename="folha-A1B2-C3D4.pdf"',
  );
  assertEquals((await PDFDocument.load(await permitido.arrayBuffer())).getPageCount(), 7);
});

Deno.test("jogo de 15 dezenas cabe na coluna sem invadir o volante", async () => {
  const pdf = await PDFDocument.create();
  const negrito = await pdf.embedFont(StandardFonts.HelveticaBold);
  const seis = "04 10 17 29 44 55";
  const quinze = "01 02 03 04 05 06 07 08 09 10 11 12 13 14 15";
  assertEquals(tamanhoDezenas(seis, negrito), 13, "jogo simples mantém a fonte grande");
  const tamanho = tamanhoDezenas(quinze, negrito);
  assert(
    negrito.widthOfTextAtSize(quinze, tamanho) <= LARGURA_DEZENAS,
    `largura ${negrito.widthOfTextAtSize(quinze, tamanho)} passa de ${LARGURA_DEZENAS}`,
  );
  assert(tamanho >= 9, "continua legível");

  const folha = folha150();
  folha.jogos[0].dezenas = Array.from({ length: 15 }, (_, i) => i + 1);
  assertEquals(new TextDecoder().decode((await gerarPdf(folha, checklist)).slice(0, 5)), "%PDF-");
});
