import { assertEquals } from "jsr:@std/assert@1";
import { VERSOES } from "./versao.ts";

Deno.test("rótulos de versão dos textos canônicos", () => {
  assertEquals(VERSOES, {
    lista: "lista-v1",
    semente: "semente-v1",
    sorteio: "sorteio-v1",
    entrada: "entrada-v1",
    montagem: "montagem-v1",
  });
});
