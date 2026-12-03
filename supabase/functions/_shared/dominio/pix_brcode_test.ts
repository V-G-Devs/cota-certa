import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import { crc16Ccitt, montarBrCode, normalizarNomeRecebedor } from "./pix_brcode.ts";
import vetores from "../../../../vetores/pix_brcode.json" with { type: "json" };

Deno.test("crc do exemplo do BCB", () => {
  const semCrc =
    "00020126580014br.gov.bcb.pix0136123e4567-e12b-12d1-a456-4266554400005204000053039865802BR5913Fulano de Tal6008BRASILIA62070503***6304";
  assertEquals(crc16Ccitt(semCrc), "1D3D");
});

Deno.test("crc CCITT-FALSE do vetor clássico 123456789", () => {
  assertEquals(crc16Ccitt("123456789"), "29B1");
});

Deno.test("reserva de 2 cotas, chave celular", () => {
  assertEquals(
    montarBrCode({
      chave: "+5511987654321",
      nomeRecebedor: "Carlos A. Silva",
      cidade: "São Paulo",
      valorCt: 5000,
      txid: "FIRMA26C07",
    }),
    "00020126360014br.gov.bcb.pix0114+5511987654321520400005303986540550.005802BR5914CARLOS A SILVA6009SAO PAULO62140510FIRMA26C07630495A1",
  );
});

Deno.test("chave e-mail e txid com sufixo de tentativa", () => {
  assertEquals(
    montarBrCode({
      chave: "carlos@email.com",
      nomeRecebedor: "CARLOS A SILVA",
      cidade: "SAO PAULO",
      valorCt: 2500,
      txid: "FIRMA26C07R2",
    }),
    "00020126380014br.gov.bcb.pix0116carlos@email.com520400005303986540525.005802BR5914CARLOS A SILVA6009SAO PAULO62160512FIRMA26C07R2630432DD",
  );
});

Deno.test("nome longo com acento corta em 25", () => {
  assertEquals(
    normalizarNomeRecebedor("João da Conceição Albuquerque Neto"),
    "JOAO DA CONCEICAO ALBUQUE",
  );
});

Deno.test("nome: pontuação some, espaços colapsam, sem espaço no fim", () => {
  assertEquals(normalizarNomeRecebedor("  ana   m. o'neil  "), "ANA M ONEIL");
  assertEquals(
    normalizarNomeRecebedor("Maria da Silva Pereira Lim a"),
    "MARIA DA SILVA PEREIRA LI",
  );
  assertEquals(normalizarNomeRecebedor("ABCDEFGHIJKLMNOPQRSTUVWX Z"), "ABCDEFGHIJKLMNOPQRSTUVWX");
});

Deno.test("valor zero omite o campo 54", () => {
  const c = montarBrCode({
    chave: "x@y.com",
    nomeRecebedor: "A",
    cidade: "B",
    valorCt: 0,
    txid: "T1",
  });
  assertEquals(c.includes("5303986" + "5802BR"), true);
  assertEquals(c.slice(-4), crc16Ccitt(c.slice(0, -4)));
});

Deno.test("cidade normalizada e cortada em 15", () => {
  const c = montarBrCode({
    chave: "x@y.com",
    nomeRecebedor: "A",
    cidade: "São José dos Campos do Sul",
    valorCt: 100,
    txid: "T1",
  });
  assertEquals(c.includes("6015SAO JOSE DOS CA"), true);
});

Deno.test("txid inválido", () => {
  assertThrows(
    () =>
      montarBrCode({ chave: "x", nomeRecebedor: "A", cidade: "B", valorCt: 100, txid: "FIRMA-26" }),
    Error,
    "txid_invalido",
  );
  assertThrows(
    () => montarBrCode({ chave: "x", nomeRecebedor: "A", cidade: "B", valorCt: 100, txid: "" }),
    Error,
    "txid_invalido",
  );
  assertThrows(
    () =>
      montarBrCode({
        chave: "x",
        nomeRecebedor: "A",
        cidade: "B",
        valorCt: 100,
        txid: "A".repeat(26),
      }),
    Error,
    "txid_invalido",
  );
});

Deno.test("valor inválido", () => {
  assertThrows(
    () => montarBrCode({ chave: "x", nomeRecebedor: "A", cidade: "B", valorCt: -1, txid: "T" }),
    Error,
    "valor_invalido",
  );
  assertThrows(
    () => montarBrCode({ chave: "x", nomeRecebedor: "A", cidade: "B", valorCt: 1.5, txid: "T" }),
    Error,
    "valor_invalido",
  );
});

for (const v of vetores) {
  Deno.test(`vetor: ${v.nome}`, () => assertEquals(montarBrCode(v.entrada), v.esperado));
}
