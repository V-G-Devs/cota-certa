# F01 — Domínio puro: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** escrever, testes primeiro, os algoritmos críticos do Cota Certa em TypeScript puro (maior resto, JCS, hash, selo, semente e surpresinha, montagem dos jogos, conferência e rateio), fixar vetores de ouro em `vetores/*.json` e portar para Dart a parte que o participante usa para verificar (JCS, hash, selo, compromisso e surpresinha), rodando os mesmos vetores.

**Depende de:** F00 (Deno configurado, app Flutter com `crypto`, CI).

**Entrega:** `supabase/functions/_shared/dominio/` com `erros.ts`, `maior_resto.ts`, `jcs.ts`, `hash.ts`, `selo.ts`, `semente.ts`, `montagem.ts`, `conferencia.ts`, `rateio.ts` e testes; `vetores/maior_resto.json`, `jcs.json`, `selo.json`, `semente.json`, `montagem.json`, `conferencia.json`, `rateio.json`; `app/lib/dominio/verificacao/` com o port Dart e testes sobre os mesmos vetores. Nenhuma I/O, nenhum banco: F04, F07, F08, F09, F11, F12 e F13 consomem este módulo.

**Decisões aplicadas:** D-14.6 (JCS RFC 8785 + SHA-256, versão no selo), D-13.12 (compromisso da semente na publicação, `entrada_hash` no fechamento, mesma semente na remontagem), D-01 (36 cotas confirmadas = 90.000), D-02 e D-13.1 (formato fixado na criação: "Só de 6", "Equilibrado", "Concentrado"; aba Manual só no modo "Eu escolho"), D-13.3 (zero jogos: não sela), D-05 e D-13.5 (devolução proporcional pelo maior resto), D-13.21 e D-13.26 (rateio pelo maior resto, desempate pelo número da cota), D-13.25 (IR só como estimativa; rateio final pelo líquido informado), D-13.30 (parcelas agrupadas pelo titular no sorteio — o chamador informa o titular), D-14.1 / L-35 (desempate e formatos determinísticos a partir da semente).

**Telas que dependem deste módulo:** E02 (resumo do formato, "N jogos · R$ · sobra"), E03 (código `XXXX-XXXX`), F05 ("Refaça o sorteio"), G02 (conferência), G03 (rateio e estimativa), X17 e X15 (devolução proporcional). Esta fase não desenha tela.

**Architecture:** funções puras e determinísticas; tudo o que é dinheiro é inteiro em centavos e as multiplicações que podem passar de 2^53 usam `BigInt`. O texto canônico é sempre JCS; os hashes são SHA-256 em hexadecimal minúsculo. Cada função lança `ErroDominio(codigo)` com código `snake_case` (o mesmo estilo dos erros de RPC). Os vetores de ouro em `vetores/` são a especificação executável: Deno e Dart leem os mesmos arquivos; mudar um vetor exige nova versão do algoritmo (`lista-v2`, `montagem-v2`…), nunca editar o valor esperado.

**Tech Stack:** Deno 2 (`deno test`, `crypto.subtle`, import de JSON com `with { type: "json" }`), `jsr:@std/assert@1`; Dart/Flutter com `package:crypto` e `dart:convert`.

**Spec:** `docs/fluxo/01-backend.md` §8.1 a §8.4 (algoritmos e tabelas de casos), `DECISOES.md`, `docs/fluxo/00-fonte/plano-cota-certa.md` Etapa 7 (formatos) e o canvas `design/canvas/project/E02-Jogos-Montados.dc.html` (composição dos formatos com 90.000).

## Global Constraints

Valem as do plano mestre. As que esta fase toca diretamente:
- Dinheiro em centavos inteiros; nenhum `float` em valor monetário; resultado sempre soma exatamente o total.
- Maior resto: centavos pelo maior resto, desempate pelo número da cota crescente, soma fechando exata (D-13.5, D-13.21).
- Selo: JCS (RFC 8785) + SHA-256; campo `v = "lista-v1"`; horários UTC `AAAA-MM-DDThh:mm:ssZ`; IDs em minúsculas; dezenas crescentes; jogos na ordem da lista; código público = 8 primeiros hex em maiúsculas no formato `XXXX-XXXX` (01 §8.2). Nunca validar só pelo prefixo.
- Custo de um jogo de n dezenas = C(n, 6) × `preco_base_ct` (lido da configuração; nunca fixo no código).
- Dois jogos nunca compartilham 6 ou mais dezenas.
- Nomes de funções exatamente os do plano mestre (seção "Domínio TS").

## Review Focus

1. Cotas entregues fora da ordem do número: o maior resto desempata pelo número da cota, não pela posição no array. Vetor "empate com entrada fora de ordem" (F01.1).
2. Dezenas fora de ordem e UUID em maiúsculas no selo: o canônico e o hash não mudam. Vetor em `selo.json` (F01.3).
3. Acentos, emoji e caracteres de controle no texto canônico: TS e Dart produzem bytes idênticos; surrogate sozinho é recusado. Vetores em `jcs.json` (F01.2 e F01.9).
4. Prêmio grande (R$ 600 milhões = 60.000.000.001 centavos) dividido em 36 cotas sem perder centavo. Vetor em `rateio.json` (F01.8).
5. Orçamento que não compra nenhum jogo (500 com base 600) ou negativo: zero jogos com `orcamento_insuficiente`, ou erro `orcamento_negativo`; nunca lista vazia "ok". Vetores em `montagem.json` (F01.5 e F01.6).

## Nomes acrescentados por esta fase (não estavam no plano mestre)

`ErroDominio` (`erros.ts`); `distribuirMaiorRestoDetalhado` (`maior_resto.ts`); `sha256Bytes` (`hash.ts`); `paraUtcSelo` e tipo `JogoParaSelo` (`selo.ts`); `calcularEntradaHash` e o tipo `EntradaFechamento` (`semente.ts`); `combinacoes`, `custoJogo`, `comporFormato`, `dezenasEmComum` e os tipos `Formato`, `ModoNumeros`, `JogoMontado`, `ViolacaoRepeticao` (`montagem.ts`); `contagensPorFaixa` e os tipos `Contagens`, `ConferenciaJogo` (`conferencia.ts`); tipos `CotaRateio`, `RateioCalculado` (`rateio.ts`). No Dart: `ErroVerificacao`, `ListaParaSelo`, `JogoParaSelo`, `SeloCalculado`, `compromissoSemente`.

---

### Tarefa F01.1: Erros do domínio e maior resto

**Files:**
- Create: `supabase/functions/_shared/dominio/erros.ts`, `supabase/functions/_shared/dominio/maior_resto.ts`, `vetores/maior_resto.json`
- Test: `supabase/functions/_shared/dominio/maior_resto_test.ts`

**Interfaces:**
- Consumes: nada.
- Produces:
  - `export class ErroDominio extends Error { constructor(readonly codigo: string, detalhe?: string) }` — `message` = código (+ detalhe).
  - `export function distribuirMaiorResto(totalCt: number, pesos: number[], desempate: number[]): number[]` — resultado na mesma ordem da entrada.
  - `export function distribuirMaiorRestoDetalhado(totalCt: number, pesos: number[], desempate: number[]): { valores: number[]; ordemResto: number[] }` — `ordemResto[i]` = posição (1 a N) da entrada `i` na ordenação por resto decrescente e `desempate` crescente; alimenta `premio_cota.ordem_resto` (F12).
  - Erros: `total_invalido` (negativo ou não inteiro seguro), `pesos_invalidos` (peso negativo, não inteiro ou soma zero), `entrada_invalida` (tamanhos diferentes, lista vazia ou `desempate` repetido).

- [ ] **Step 1: Criar o vetor e escrever o teste que falha**

`vetores/maior_resto.json`:

```json
{
  "versao": 1,
  "casos": [
    {"nome":"devolucao proporcional 600 em 36 cotas (D-13.5)","entrada":{"totalCt":600,"pesos":[1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1],"desempate":[1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36]},"esperado":[17,17,17,17,17,17,17,17,17,17,17,17,17,17,17,17,17,17,17,17,17,17,17,17,16,16,16,16,16,16,16,16,16,16,16,16]},
    {"nome":"100 em 3 cotas, empate decidido pelo numero","entrada":{"totalCt":100,"pesos":[1,1,1],"desempate":[1,2,3]},"esperado":[34,33,33]},
    {"nome":"empate com entrada fora de ordem","entrada":{"totalCt":100,"pesos":[1,1,1],"desempate":[3,1,2]},"esperado":[33,34,33]},
    {"nome":"exemplo da Virada 83999 em 36 cotas","entrada":{"totalCt":83999,"pesos":[1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1],"desempate":[1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36]},"esperado":[2334,2334,2334,2334,2334,2334,2334,2334,2334,2334,2334,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333,2333]},
    {"nome":"pesos diferentes","entrada":{"totalCt":1000,"pesos":[1,2],"desempate":[1,2]},"esperado":[333,667]},
    {"nome":"total zero","entrada":{"totalCt":0,"pesos":[1,1],"desempate":[1,2]},"esperado":[0,0]}
  ],
  "invalidos": [
    {"nome":"soma dos pesos zero","entrada":{"totalCt":10,"pesos":[0,0],"desempate":[1,2]},"erro":"pesos_invalidos"},
    {"nome":"total negativo","entrada":{"totalCt":-1,"pesos":[1],"desempate":[1]},"erro":"total_invalido"},
    {"nome":"tamanhos diferentes","entrada":{"totalCt":10,"pesos":[1,1],"desempate":[1]},"erro":"entrada_invalida"},
    {"nome":"desempate repetido","entrada":{"totalCt":10,"pesos":[1,1],"desempate":[1,1]},"erro":"entrada_invalida"}
  ]
}
```

```ts
// supabase/functions/_shared/dominio/maior_resto_test.ts
import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import vetores from "../../../../vetores/maior_resto.json" with { type: "json" };
import { distribuirMaiorResto, distribuirMaiorRestoDetalhado } from "./maior_resto.ts";
import { ErroDominio } from "./erros.ts";

for (const c of vetores.casos) {
  Deno.test(`maior resto: ${c.nome}`, () => {
    const r = distribuirMaiorResto(c.entrada.totalCt, c.entrada.pesos, c.entrada.desempate);
    assertEquals(r, c.esperado);
    assertEquals(r.reduce((a, b) => a + b, 0), c.entrada.totalCt);
  });
}
for (const c of vetores.invalidos) {
  Deno.test(`maior resto recusa: ${c.nome}`, () => {
    const e = assertThrows(
      () => distribuirMaiorResto(c.entrada.totalCt, c.entrada.pesos, c.entrada.desempate),
      ErroDominio,
    );
    assertEquals(e.codigo, c.erro);
  });
}
Deno.test("ordem do resto segue resto desc e número asc", () => {
  assertEquals(distribuirMaiorRestoDetalhado(100, [1, 1, 1], [3, 1, 2]).ordemResto, [3, 1, 2]);
  assertEquals(distribuirMaiorRestoDetalhado(1000, [1, 2], [1, 2]).ordemResto, [2, 1]);
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `deno test supabase/functions/_shared/dominio/maior_resto_test.ts`
Expected: FAIL com `Module not found ".../maior_resto.ts"`.

- [ ] **Step 3: Implementar `distribuirMaiorRestoDetalhado` e `distribuirMaiorResto` (wrapper) em `maior_resto.ts`**

Exatamente o 01 §8.4: `W = soma(pesos)`; `numerador = total × peso` em `BigInt`; `parcela = numerador / W`; `resto = numerador % W`; `faltam = total − soma(parcelas)`; ordenar índices por `resto` decrescente e `desempate` crescente; +1 centavo para os primeiros `faltam`. Validar inteiros seguros com `Number.isSafeInteger`.

- [ ] **Step 4: Rodar e ver passar**

Run: `deno test supabase/functions/_shared/dominio`
Expected: `ok | 12 passed | 0 failed` (11 deste arquivo + `versao_test`).

- [ ] **Step 5: Commit**

```bash
git add vetores/maior_resto.json supabase/functions/_shared/dominio/erros.ts supabase/functions/_shared/dominio/maior_resto.ts supabase/functions/_shared/dominio/maior_resto_test.ts
git commit -m "feat(f01): maior resto com desempate pelo numero da cota e vetores de ouro"
```

---

### Tarefa F01.2: JCS (RFC 8785) e SHA-256

**Files:**
- Create: `supabase/functions/_shared/dominio/jcs.ts`, `supabase/functions/_shared/dominio/hash.ts`, `vetores/jcs.json`
- Test: `supabase/functions/_shared/dominio/jcs_test.ts`, `supabase/functions/_shared/dominio/hash_test.ts`

**Interfaces:**
- Consumes: `ErroDominio` (F01.1).
- Produces:
  - `export function canonicalizar(valor: unknown): string` — aceita `null`, `boolean`, inteiros seguros, `string`, arrays e objetos simples. Erros: `numero_nao_inteiro` (decimal, `NaN`, fora de ±(2^53−1)), `texto_invalido` (surrogate UTF-16 sozinho), `valor_invalido` (`undefined`, função, `Date`, `BigInt`, `Map` etc.).
  - `export async function sha256Hex(texto: string | Uint8Array): Promise<string>` — `string` vira bytes UTF-8; saída hex minúsculo com 64 caracteres.
  - `export async function sha256Bytes(texto: string | Uint8Array): Promise<Uint8Array>` — os 32 bytes (usado pela surpresinha).

- [ ] **Step 1: Criar o vetor e escrever os testes que falham**

`vetores/jcs.json`:

```json
{
  "versao": 1,
  "casos": [
    {"nome":"ordem de chaves e aninhamento","entrada":{"b":2,"a":{"d":[3,1],"c":"x"}},"canonico":"{\"a\":{\"c\":\"x\",\"d\":[3,1]},\"b\":2}","sha256":"e73304b60000ad0445c16ee65086f01a4749edfbca110d6ba9d6592ceed2aa1c"},
    {"nome":"escapes e unicode","entrada":{"t":"\u0007\n\"\\é😀/\u001f"},"canonico":"{\"t\":\"\\u0007\\n\\\"\\\\é😀/\\u001f\"}","sha256":"e5892d48a040637e78f4f92ac67cb1bfb5a79cb1fdf9543333e910c04a742306"},
    {"nome":"chaves nao ascii ordenadas por UTF-16","entrada":{"é":1,"Z":2,"a":3,"😀":4,"￿":5},"canonico":"{\"Z\":2,\"a\":3,\"é\":1,\"😀\":4,\"￿\":5}","sha256":"f90f0a2b59de65587e93f09bb512f1dd55cc71395bcb9297a8e0c9e24592f743"},
    {"nome":"literais e negativos","entrada":[null,true,false,0,-7,9007199254740991,""],"canonico":"[null,true,false,0,-7,9007199254740991,\"\"]","sha256":"f68f4c7005da26508d6f69cf4a1f77e3b69b1933c3accf1c8c5cc51a57293f7b"}
  ],
  "invalidos": [
    {"nome":"decimal","entrada":{"x":1.5},"erro":"numero_nao_inteiro"},
    {"nome":"fora do inteiro seguro","entrada":{"x":9007199254740992},"erro":"numero_nao_inteiro"},
    {"nome":"surrogate sozinho","entrada":{"t":"\ud800"},"erro":"texto_invalido"}
  ]
}
```

O terceiro caso prova a ordenação por unidade UTF-16 (o emoji, surrogate `D83D`, vem antes de `U+FFFF`; em ordem de code point seria o contrário).

```ts
// jcs_test.ts
for (const c of vetores.casos) {
  Deno.test(`jcs: ${c.nome}`, async () => {
    const canonico = canonicalizar(c.entrada);
    assertEquals(canonico, c.canonico);
    assertEquals(await sha256Hex(canonico), c.sha256);
  });
}
for (const c of vetores.invalidos) {
  Deno.test(`jcs recusa: ${c.nome}`, () => {
    assertEquals(assertThrows(() => canonicalizar(c.entrada), ErroDominio).codigo, c.erro);
  });
}
Deno.test("jcs recusa undefined e Date", () => {
  assertEquals(assertThrows(() => canonicalizar({ a: undefined }), ErroDominio).codigo, "valor_invalido");
  assertEquals(assertThrows(() => canonicalizar(new Date(0)), ErroDominio).codigo, "valor_invalido");
});
```

```ts
// hash_test.ts
Deno.test("sha256 de texto e de bytes", async () => {
  assertEquals(await sha256Hex(""), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
  assertEquals(await sha256Hex("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
  assertEquals(await sha256Hex(new Uint8Array([0x61, 0x62, 0x63])), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
  assertEquals(await sha256Hex("é"), "4a99557e4033c3539de2eb65472017cad5f9557f7a0625a09f1c3f6e2ba69c4c");
  assertEquals((await sha256Bytes("abc")).length, 32);
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `deno test supabase/functions/_shared/dominio`
Expected: FAIL com `Module not found ".../jcs.ts"`.

- [ ] **Step 3: Implementar `canonicalizar` em `jcs.ts` e `sha256Hex`/`sha256Bytes` em `hash.ts`**

Serializador próprio (não depender de `JSON.stringify` para objetos): chaves ordenadas com a comparação padrão de `string` do JS (unidades UTF-16), sem espaços. Strings: `"` → `\"`, `\` → `\\`, `\b \f \n \r \t` na forma curta, outros < `0x20` como `\u00xx` com hex minúsculo, todo o resto literal (inclusive `/` e não ASCII); surrogate sem par → `texto_invalido`. Números só inteiros seguros, escritos em decimal sem `+` nem zeros à esquerda. Hash com `crypto.subtle.digest("SHA-256", …)` e `TextEncoder`.

- [ ] **Step 4: Rodar e ver passar**

Run: `deno test supabase/functions/_shared/dominio`
Expected: `ok | 21 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add vetores/jcs.json supabase/functions/_shared/dominio/jcs.ts supabase/functions/_shared/dominio/hash.ts supabase/functions/_shared/dominio/jcs_test.ts supabase/functions/_shared/dominio/hash_test.ts
git commit -m "feat(f01): canonicalizacao jcs e sha256 com vetores de ouro"
```

---

### Tarefa F01.3: Selo da lista (código C028-3EBE)

**Files:**
- Create: `supabase/functions/_shared/dominio/selo.ts`, `vetores/selo.json`
- Test: `supabase/functions/_shared/dominio/selo_test.ts`

**Interfaces:**
- Consumes: `canonicalizar`, `sha256Hex`, `VERSOES.lista` (F00.3).
- Produces:
  - `export type JogoParaSelo = { ordem: number; dezenas: number[]; custoCt: number };`
  - `export type ListaParaSelo = { bolaoId: string; concurso: number; configVersao: number; formato: string; seladaEm: string; jogos: JogoParaSelo[] };`
  - `export async function calcularSelo(lista: ListaParaSelo): Promise<{ versao: "v1"; canonico: string; hashHex: string; codigoPublico: string }>`
  - `export function paraUtcSelo(instante: Date): string` — `AAAA-MM-DDThh:mm:ssZ`, milissegundos descartados.
  - Objeto canônico: `{ bolao_id, concurso, config_versao, formato, jogos: [{ custo_ct, dezenas, ordem }], selada_em, v: "lista-v1" }`, `bolao_id` em minúsculas, dezenas crescentes, jogos na ordem recebida.
  - Papel desta função (reconciliação, item 15): o selo **oficial** é calculado dentro do banco, em `selar_lista` (F08), pelo serializador `interno.canonico_lista_v1` + `digest(..., 'sha256')`, na mesma transação do estado e do evento. O `calcularSelo` do TS e o port Dart (F01.10) **não gravam selo**: servem para verificar (F13 `verificar_lista`, "Refaça o sorteio", `/v/CODIGO`) e para testes. Os três (SQL, TS e Dart) ficam presos ao mesmo vetor `C028-3EBE` deste arquivo: o pgTAP da F08 (e o de F00.2) obriga `c0283ebe…` no banco, e este teste obriga o mesmo valor no TS. Qualquer divergência entre eles é defeito; mudar o canônico exige `lista-v2` nos três.
  - Erros: `lista_invalida` (sem jogos, `ordem` repetida, dezena fora de 1–60 ou repetida, custo não inteiro), `data_invalida` (`seladaEm` fora do formato).

- [ ] **Step 1: Criar o vetor e escrever o teste que falha**

`vetores/selo.json` (o primeiro caso é o vetor do 01 §8.2: selo manual às 20:04 de 30/12 em Brasília = 23:04 UTC; o sorteio da Virada 2026 é em 31/12/2026, nunca 01/01. O `concurso` 3100 é só um número fixo do vetor, não o do seed de desenvolvimento, que usa 0 até a F17 confirmar o real; não trocar, porque faz parte do hash `C028-3EBE`):

```json
{
  "versao": 1,
  "casos": [
    {"nome":"vetor do 01 8.2 (selo manual 30/12 20:04 BRT = 23:04 UTC)","entrada":{"bolaoId":"00000000-0000-0000-0000-000000000001","concurso":3100,"configVersao":1,"formato":"so6","seladaEm":"2026-12-30T23:04:00Z","jogos":[{"ordem":1,"dezenas":[6,10,17,23,41,58],"custoCt":600},{"ordem":2,"dezenas":[3,10,17,29,44,51],"custoCt":600}]},"esperado":{"versao":"v1","canonico":"{\"bolao_id\":\"00000000-0000-0000-0000-000000000001\",\"concurso\":3100,\"config_versao\":1,\"formato\":\"so6\",\"jogos\":[{\"custo_ct\":600,\"dezenas\":[6,10,17,23,41,58],\"ordem\":1},{\"custo_ct\":600,\"dezenas\":[3,10,17,29,44,51],\"ordem\":2}],\"selada_em\":\"2026-12-30T23:04:00Z\",\"v\":\"lista-v1\"}","hashHex":"c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541","codigoPublico":"C028-3EBE"}},
    {"nome":"dezenas fora de ordem e id em maiusculas canonizam igual","entrada":{"bolaoId":"00000000-0000-0000-0000-000000000001","concurso":3100,"configVersao":1,"formato":"so6","seladaEm":"2026-12-30T23:04:00Z","jogos":[{"ordem":1,"dezenas":[58,41,23,17,10,6],"custoCt":600},{"ordem":2,"dezenas":[3,10,17,29,44,51],"custoCt":600}]},"esperado":{"versao":"v1","canonico":"{\"bolao_id\":\"00000000-0000-0000-0000-000000000001\",\"concurso\":3100,\"config_versao\":1,\"formato\":\"so6\",\"jogos\":[{\"custo_ct\":600,\"dezenas\":[6,10,17,23,41,58],\"ordem\":1},{\"custo_ct\":600,\"dezenas\":[3,10,17,29,44,51],\"ordem\":2}],\"selada_em\":\"2026-12-30T23:04:00Z\",\"v\":\"lista-v1\"}","hashHex":"c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541","codigoPublico":"C028-3EBE"}},
    {"nome":"alterar uma dezena muda o hash","entrada":{"bolaoId":"00000000-0000-0000-0000-000000000001","concurso":3100,"configVersao":1,"formato":"so6","seladaEm":"2026-12-30T23:04:00Z","jogos":[{"ordem":1,"dezenas":[6,10,17,23,41,59],"custoCt":600},{"ordem":2,"dezenas":[3,10,17,29,44,51],"custoCt":600}]},"esperado":{"versao":"v1","canonico":"{\"bolao_id\":\"00000000-0000-0000-0000-000000000001\",\"concurso\":3100,\"config_versao\":1,\"formato\":\"so6\",\"jogos\":[{\"custo_ct\":600,\"dezenas\":[6,10,17,23,41,59],\"ordem\":1},{\"custo_ct\":600,\"dezenas\":[3,10,17,29,44,51],\"ordem\":2}],\"selada_em\":\"2026-12-30T23:04:00Z\",\"v\":\"lista-v1\"}","hashHex":"0827c283e9f6ae2825194c21cfae0fa37811d6a43edc6a120d6ef44db195ecf2","codigoPublico":"0827-C283"}},
    {"nome":"alterar um custo muda o hash","entrada":{"bolaoId":"00000000-0000-0000-0000-000000000001","concurso":3100,"configVersao":1,"formato":"so6","seladaEm":"2026-12-30T23:04:00Z","jogos":[{"ordem":1,"dezenas":[6,10,17,23,41,58],"custoCt":600},{"ordem":2,"dezenas":[3,10,17,29,44,51],"custoCt":601}]},"esperado":{"versao":"v1","canonico":"{\"bolao_id\":\"00000000-0000-0000-0000-000000000001\",\"concurso\":3100,\"config_versao\":1,\"formato\":\"so6\",\"jogos\":[{\"custo_ct\":600,\"dezenas\":[6,10,17,23,41,58],\"ordem\":1},{\"custo_ct\":601,\"dezenas\":[3,10,17,29,44,51],\"ordem\":2}],\"selada_em\":\"2026-12-30T23:04:00Z\",\"v\":\"lista-v1\"}","hashHex":"6408dcaae9d05699df1d0cb1872f1635705f8fc47e68f7b80ab0894aae6bb9c5","codigoPublico":"6408-DCAA"}}
  ]
}
```

```ts
// selo_test.ts
for (const c of vetores.casos) {
  Deno.test(`selo: ${c.nome}`, async () => {
    assertEquals(await calcularSelo(c.entrada), c.esperado);
  });
}
Deno.test("trocar a ordem de dois jogos muda o hash", async () => {
  const base = vetores.casos[0].entrada;
  const trocada = { ...base, jogos: [{ ...base.jogos[1], ordem: 1 }, { ...base.jogos[0], ordem: 2 }] };
  assertNotEquals((await calcularSelo(trocada)).hashHex, vetores.casos[0].esperado.hashHex);
});
Deno.test("horário do selo em UTC sem milissegundos", () => {
  assertEquals(paraUtcSelo(new Date("2026-12-30T20:04:00.789-03:00")), "2026-12-30T23:04:00Z");
});
Deno.test("selo recusa lista inválida e data fora do formato", async () => {
  const base = vetores.casos[0].entrada;
  const e1 = await assertRejects(() => calcularSelo({ ...base, jogos: [] }), ErroDominio);
  assertEquals(e1.codigo, "lista_invalida");
  const e2 = await assertRejects(() => calcularSelo({ ...base, jogos: [{ ordem: 1, dezenas: [1, 1, 2, 3, 4, 5], custoCt: 600 }] }), ErroDominio);
  assertEquals(e2.codigo, "lista_invalida");
  const e3 = await assertRejects(() => calcularSelo({ ...base, seladaEm: "2026-12-30 20:04" }), ErroDominio);
  assertEquals(e3.codigo, "data_invalida");
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `deno test supabase/functions/_shared/dominio/selo_test.ts`
Expected: FAIL com `Module not found ".../selo.ts"`.

- [ ] **Step 3: Implementar `calcularSelo` e `paraUtcSelo` em `selo.ts`**

Montar o objeto canônico descrito em Interfaces, `canonicalizar`, `sha256Hex`, `codigoPublico = (hash[0..4] + "-" + hash[4..8]).toUpperCase()`. `seladaEm` validado por `/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/`.

- [ ] **Step 4: Rodar e ver passar**

Run: `deno test supabase/functions/_shared/dominio`
Expected: `ok | 28 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add vetores/selo.json supabase/functions/_shared/dominio/selo.ts supabase/functions/_shared/dominio/selo_test.ts
git commit -m "feat(f01): selo lista-v1 com jcs e codigo publico C028-3EBE"
```

---

### Tarefa F01.4: Compromisso da semente, entrada do fechamento e surpresinha

**Files:**
- Create: `supabase/functions/_shared/dominio/semente.ts`, `vetores/semente.json`
- Test: `supabase/functions/_shared/dominio/semente_test.ts`

**Interfaces:**
- Consumes: `canonicalizar`, `sha256Hex`, `sha256Bytes`, `VERSOES`.
- Produces:
  - `export async function compromissoSemente(bolaoId: string, sementeHex: string): Promise<string>` = `sha256Hex(canonicalizar(["semente-v1", bolaoId.toLowerCase(), sementeHex]))`. É a forma JCS do `"semente-v1" | bolaoId | semente` do plano mestre e do `canon("semente-v1", bolao_id, semente)` do 01 §8.2. F04 (`publicar_bolao`) grava o mesmo valor; como só há UUID e hex, o SQL equivalente é `encode(digest(convert_to('["semente-v1","' || p_bolao_id::text || '","' || encode(semente, 'hex') || '"]', 'UTF8'), 'sha256'), 'hex')`.
  - `export type EntradaFechamento = { compromissoHex: string; formato: string; modoNumeros: string; ranking: [number, number][] }` e `export async function calcularEntradaHash(e: EntradaFechamento): Promise<string>` = `sha256Hex(canonicalizar({ compromisso: e.compromissoHex, formato: e.formato, modo_numeros: e.modoNumeros, ranking: <pares ordenados por dezena crescente>, v: "entrada-v1" }))` — mesmo texto de `interno.canonico_entrada_v1` (F08.1; reconciliação, item 32): `ranking` é `[[dezena, votos], ...]` com a contagem de `interno.ranking_sugestoes` (F07.3), por dezena crescente, **sem a semente** (só revelada no selo, D-13.12) e sem o desempate `ranking-desempate-v1` (aplicado depois, na Edge, por `ordenarRanking` da F07.4). Erros: `entrada_invalida` (dezena fora de 1–60 ou repetida, votos não inteiros ou < 1). A F08 grava `fechamento.entrada_hash = digest(canonico_entrada_v1)` no banco; esta função confere o mesmo valor pelo vetor.
  - `export async function gerarSurpresinha(sementeHex: string, contexto: string, quantidade: number, universo = 60, dezenas = 6): Promise<number[][]>`
  - Erros: `semente_invalida` (não casa `/^[0-9a-f]{64}$/`), `parametro_invalido` (`universo` fora de 1–255, `dezenas` fora de 1–`universo`, `quantidade` negativa ou não inteira).

- [ ] **Step 1: Criar o vetor e escrever o teste que falha**

`vetores/semente.json` (semente de teste = bytes 00 a 1f):

```json
{
  "versao": 1,
  "compromisso": [
    {"nome":"compromisso da semente de teste","entrada":{"bolaoId":"00000000-0000-0000-0000-000000000001","sementeHex":"000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f"},"canonico":"[\"semente-v1\",\"00000000-0000-0000-0000-000000000001\",\"000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f\"]","esperado":"8c7873f3837eb6f395dca5b42348e0a9db0542fbbe59d3ad8c35b36651acdae4"}
  ],
  "entradaHash": [
    {"nome":"entrada do fechamento (votos por dezena, sem semente)","entrada":{"compromissoHex":"8c7873f3837eb6f395dca5b42348e0a9db0542fbbe59d3ad8c35b36651acdae4","formato":"so6","modoNumeros":"sugestoes","ranking":[[6,2],[10,4],[17,3],[23,3],[41,1],[58,1]]},"canonico":"{\"compromisso\":\"8c7873f3837eb6f395dca5b42348e0a9db0542fbbe59d3ad8c35b36651acdae4\",\"formato\":\"so6\",\"modo_numeros\":\"sugestoes\",\"ranking\":[[6,2],[10,4],[17,3],[23,3],[41,1],[58,1]],\"v\":\"entrada-v1\"}","esperado":"cbb4bba7b8b01df00b498e74c12c6da840f30eccb79d1eedbf872b6a33613efb"},
    {"nome":"pares fora de ordem canonizam igual","entrada":{"compromissoHex":"8c7873f3837eb6f395dca5b42348e0a9db0542fbbe59d3ad8c35b36651acdae4","formato":"so6","modoNumeros":"sugestoes","ranking":[[58,1],[10,4],[6,2],[41,1],[23,3],[17,3]]},"canonico":"{\"compromisso\":\"8c7873f3837eb6f395dca5b42348e0a9db0542fbbe59d3ad8c35b36651acdae4\",\"formato\":\"so6\",\"modo_numeros\":\"sugestoes\",\"ranking\":[[6,2],[10,4],[17,3],[23,3],[41,1],[58,1]],\"v\":\"entrada-v1\"}","esperado":"cbb4bba7b8b01df00b498e74c12c6da840f30eccb79d1eedbf872b6a33613efb"}
  ],
  "primeiroBloco": {"entrada":"[\"sorteio-v1\",\"000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f\",\"teste\",0]","sha256":"aaed3798d1aaa7fa636b003b4817dceb8150903d009e2f3949512c4ef971cefb"},
  "surpresinha": [
    {"nome":"tres jogos de 6","entrada":{"sementeHex":"000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f","contexto":"teste","quantidade":3},"esperado":[[30,33,48,51,56,58],[1,13,24,40,48,60],[2,10,21,25,41,56]]},
    {"nome":"jogo de 9 dezenas","entrada":{"sementeHex":"000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f","contexto":"jogo-1-0","quantidade":1,"dezenas":9},"esperado":[[7,15,26,35,37,52,53,59,60]]},
    {"nome":"contexto de montagem jogo 3","entrada":{"sementeHex":"000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f","contexto":"jogo-3-0","quantidade":1},"esperado":[[9,20,22,31,44,57]]},
    {"nome":"outra semente","entrada":{"sementeHex":"ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff","contexto":"jogo-1-0","quantidade":2},"esperado":[[15,24,28,34,38,56],[11,16,22,43,49,50]]},
    {"nome":"universo pequeno forca rejeicao (universo 7, 6 dezenas)","entrada":{"sementeHex":"000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f","contexto":"teste","quantidade":2,"universo":7,"dezenas":6},"esperado":[[1,2,3,4,6,7],[1,2,3,4,5,6]]}
  ],
  "invalidos": [
    {"nome":"semente curta","entrada":{"sementeHex":"abc"},"erro":"semente_invalida"},
    {"nome":"semente nao hex","entrada":{"sementeHex":"zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz"},"erro":"semente_invalida"}
  ]
}
```

```ts
// semente_test.ts
for (const c of vetores.compromisso) {
  Deno.test(`compromisso: ${c.nome}`, async () => {
    assertEquals(canonicalizar(["semente-v1", c.entrada.bolaoId, c.entrada.sementeHex]), c.canonico);
    assertEquals(await compromissoSemente(c.entrada.bolaoId, c.entrada.sementeHex), c.esperado);
    assertEquals(await compromissoSemente(c.entrada.bolaoId.toUpperCase(), c.entrada.sementeHex), c.esperado);
  });
}
for (const c of vetores.entradaHash) {
  Deno.test(`entrada: ${c.nome}`, async () => {
    assertEquals(await calcularEntradaHash(c.entrada as EntradaFechamento), c.esperado);
    assertEquals(await sha256Hex(c.canonico), c.esperado);
  });
}
Deno.test("primeiro bloco do fluxo de bytes", async () => {
  assertEquals(await sha256Hex(vetores.primeiroBloco.entrada), vetores.primeiroBloco.sha256);
});
for (const c of vetores.surpresinha) {
  Deno.test(`surpresinha: ${c.nome}`, async () => {
    const e = c.entrada;
    assertEquals(await gerarSurpresinha(e.sementeHex, e.contexto, e.quantidade, e.universo ?? 60, e.dezenas ?? 6), c.esperado);
  });
}
Deno.test("mesma semente e contexto reproduzem; semente alterada muda", async () => {
  const s = vetores.surpresinha[0].entrada.sementeHex;
  assertEquals(await gerarSurpresinha(s, "x", 5), await gerarSurpresinha(s, "x", 5));
  assertNotEquals(await gerarSurpresinha(s, "x", 5), await gerarSurpresinha("f".repeat(64), "x", 5));
});
for (const c of vetores.invalidos) {
  Deno.test(`semente recusa: ${c.nome}`, async () => {
    const e = await assertRejects(() => gerarSurpresinha(c.entrada.sementeHex, "x", 1), ErroDominio);
    assertEquals(e.codigo, c.erro);
  });
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `deno test supabase/functions/_shared/dominio/semente_test.ts`
Expected: FAIL com `Module not found ".../semente.ts"`.

- [ ] **Step 3: Implementar em `semente.ts`**

`gerarSurpresinha` (algoritmo `sorteio-v1`, não determinado só pela assinatura; seguir exatamente, porque o Dart repete):

```text
limite = 256 - (256 mod universo)            # 240 para universo 60: rejeição evita viés de módulo
fluxo de bytes = concatenação de sha256Bytes(canonicalizar(["sorteio-v1", sementeHex, contexto, c]))
                 para c = 0, 1, 2, …        # contador inteiro, um bloco de 32 bytes por vez
para cada um dos `quantidade` jogos (o fluxo continua entre jogos, não reinicia):
    escolhidas = {}
    enquanto |escolhidas| < dezenas:
        b = próximo byte do fluxo
        se b >= limite: descartar
        v = (b mod universo) + 1
        se v já está em escolhidas: descartar   # sem reposição
        senão: acrescentar v
    jogo = escolhidas em ordem crescente
```

- [ ] **Step 4: Rodar e ver passar**

Run: `deno test supabase/functions/_shared/dominio`
Expected: `ok | 39 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add vetores/semente.json supabase/functions/_shared/dominio/semente.ts supabase/functions/_shared/dominio/semente_test.ts
git commit -m "feat(f01): compromisso da semente, entrada do fechamento e surpresinha sorteio-v1"
```

---

### Tarefa F01.5: Custos e composição dos formatos

**Files:**
- Create: `supabase/functions/_shared/dominio/montagem.ts` (parte 1), `vetores/montagem.json` (seções `custos` e `composicao`)
- Test: `supabase/functions/_shared/dominio/montagem_composicao_test.ts`

**Interfaces:**
- Consumes: `ErroDominio`.
- Produces:
  - `export type Formato = "so6" | "equilibrado" | "concentrado";`
  - `export function combinacoes(n: number, k: number): number` — C(n, k); 0 se `k < 0` ou `k > n`.
  - `export function custoJogo(dezenas: number, precoBaseCt: number): number` = `combinacoes(dezenas, 6) × precoBaseCt`. F04 (`simular_jogos`, B02) também usa.
  - `export function comporFormato(formato: Formato, orcamentoCt: number, precoBaseCt: number, maxDezenas: number, maxJogos?: number): { tamanhos: number[]; custoCt: number; sobraCt: number; motivoSobra: "capacidade_canal" | null }` — `tamanhos` = quantidade de dezenas de cada jogo, em ordem decrescente (jogos grandes primeiro).
  - Erros: `orcamento_negativo`, `parametro_invalido` (preço ≤ 0, `maxDezenas` < 6).

- [ ] **Step 1: Criar as seções do vetor e escrever o teste que falha**

`vetores/montagem.json` (parte desta tarefa; F01.6 acrescenta `sementeHex` e `listas`):

```json
{
  "versao": 1,
  "custos": [
    {"dezenas":6,"precoBaseCt":600,"custoCt":600},
    {"dezenas":7,"precoBaseCt":600,"custoCt":4200},
    {"dezenas":8,"precoBaseCt":600,"custoCt":16800},
    {"dezenas":9,"precoBaseCt":600,"custoCt":50400},
    {"dezenas":15,"precoBaseCt":600,"custoCt":3003000}
  ],
  "composicao": [
    {"nome":"planejado, so de 6 (40 x 2500)","entrada":{"formato":"so6","orcamentoCt":100000,"precoBaseCt":600,"maxDezenas":15},"esperado":{"tamanhos":{"6":166},"custoCt":99600,"sobraCt":400,"situacao":"ok","motivoSobra":null}},
    {"nome":"elastico, 36 cotas confirmadas (D-01)","entrada":{"formato":"so6","orcamentoCt":90000,"precoBaseCt":600,"maxDezenas":15},"esperado":{"tamanhos":{"6":150},"custoCt":90000,"sobraCt":0,"situacao":"ok","motivoSobra":null}},
    {"nome":"orcamento insuficiente (D-13.3)","entrada":{"formato":"so6","orcamentoCt":500,"precoBaseCt":600,"maxDezenas":15},"esperado":{"tamanhos":{},"custoCt":0,"sobraCt":500,"situacao":"orcamento_insuficiente","motivoSobra":null}},
    {"nome":"equilibrado do canvas E02","entrada":{"formato":"equilibrado","orcamentoCt":90000,"precoBaseCt":600,"maxDezenas":15},"esperado":{"tamanhos":{"8":2,"6":94},"custoCt":90000,"sobraCt":0,"situacao":"ok","motivoSobra":null}},
    {"nome":"equilibrado pequeno usa jogo de 7","entrada":{"formato":"equilibrado","orcamentoCt":10000,"precoBaseCt":600,"maxDezenas":15},"esperado":{"tamanhos":{"7":1,"6":9},"custoCt":9600,"sobraCt":400,"situacao":"ok","motivoSobra":null}},
    {"nome":"concentrado do canvas E02","entrada":{"formato":"concentrado","orcamentoCt":90000,"precoBaseCt":600,"maxDezenas":15},"esperado":{"tamanhos":{"9":1,"8":1,"6":38},"custoCt":90000,"sobraCt":0,"situacao":"ok","motivoSobra":null}},
    {"nome":"concentrado pequeno vira so de 6","entrada":{"formato":"concentrado","orcamentoCt":3000,"precoBaseCt":600,"maxDezenas":15},"esperado":{"tamanhos":{"6":5},"custoCt":3000,"sobraCt":0,"situacao":"ok","motivoSobra":null}},
    {"nome":"capacidade do canal","entrada":{"formato":"so6","orcamentoCt":90000,"precoBaseCt":600,"maxDezenas":15,"maxJogos":100},"esperado":{"tamanhos":{"6":100},"custoCt":60000,"sobraCt":30000,"situacao":"ok","motivoSobra":"capacidade_canal"}}
  ]
}
```

```ts
// montagem_composicao_test.ts
const contar = (t: number[]) => t.reduce<Record<string, number>>((m, n) => ({ ...m, [n]: (m[n] ?? 0) + 1 }), {});

Deno.test("C(8,6) = 28", () => assertEquals(combinacoes(8, 6), 28));
for (const c of vetores.custos) {
  Deno.test(`custo de jogo de ${c.dezenas}`, () => assertEquals(custoJogo(c.dezenas, c.precoBaseCt), c.custoCt));
}
for (const c of vetores.composicao) {
  Deno.test(`composição: ${c.nome}`, () => {
    const e = c.entrada;
    const r = comporFormato(e.formato as Formato, e.orcamentoCt, e.precoBaseCt, e.maxDezenas, e.maxJogos);
    assertEquals(contar(r.tamanhos), c.esperado.tamanhos);
    assertEquals([r.custoCt, r.sobraCt, r.motivoSobra], [c.esperado.custoCt, c.esperado.sobraCt, c.esperado.motivoSobra]);
    assertEquals(r.tamanhos, [...r.tamanhos].sort((a, b) => b - a));
  });
}
Deno.test("orçamento negativo é divergência", () => {
  assertEquals(assertThrows(() => comporFormato("so6", -1, 600, 15), ErroDominio).codigo, "orcamento_negativo");
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `deno test supabase/functions/_shared/dominio/montagem_composicao_test.ts`
Expected: FAIL com `Module not found ".../montagem.ts"`.

- [ ] **Step 3: Implementar `combinacoes`, `custoJogo` e `comporFormato`**

Regra `montagem-v1` (fixada aqui conforme D-14.1 e confirmada pela reconciliação, item 18; bate com os números do canvas E02 para 90.000; sobra menor que um jogo não entra):

```text
so6:          nenhum jogo grande
equilibrado:  metade = floor(orcamento / 2)
              se maxDezenas >= 8 e floor(metade / custo(8)) >= 1: floor(metade / custo(8)) jogos de 8
              senão se floor(metade / custo(7)) >= 1:           floor(metade / custo(7)) jogos de 7
concentrado:  grande = floor(orcamento * 3 / 4)
              para n de maxDezenas até 7 (decrescente): se custo(n) <= grande: um jogo de n; grande -= custo(n)
todos:        com o que sobrou do orcamento, jogos de 6 enquanto couber (01 §8.1)
maxJogos:     se informado, para de acrescentar ao atingir; sobra >= preço base nesse caso => motivoSobra "capacidade_canal"
```

- [ ] **Step 4: Rodar e ver passar**

Run: `deno test supabase/functions/_shared/dominio`
Expected: `ok | 54 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add vetores/montagem.json supabase/functions/_shared/dominio/montagem.ts supabase/functions/_shared/dominio/montagem_composicao_test.ts
git commit -m "feat(f01): custo dos jogos e composicao dos formatos so6, equilibrado e concentrado"
```

---

### Tarefa F01.6: Montagem dos jogos (ranking, surpresinha, manual e repetição)

**Files:**
- Modify: `supabase/functions/_shared/dominio/montagem.ts` (acrescenta `montarJogos`), `vetores/montagem.json` (acrescenta `sementeHex` e `listas`)
- Test: `supabase/functions/_shared/dominio/montagem_test.ts`

**Interfaces:**
- Consumes: `comporFormato`, `custoJogo` (F01.5), `gerarSurpresinha` (F01.4).
- Produces (reconciliação, item 16: `montarJogos` retorna `Promise<ListaMontada>`, porque a surpresinha usa `crypto.subtle`; quem chama sempre usa `await`):
  - `export type ModoNumeros = "sugestoes" | "surpresinha" | "manual";`
  - `export type EntradaMontagem = { formato: Formato; modoNumeros: ModoNumeros; orcamentoCt: number; precoBaseCt: number; maxDezenas: number; maxJogos?: number; universo?: number; sementeHex: string; ranking: number[]; jogosManuais: number[][] };`
  - `export type JogoMontado = { ordem: number; dezenas: number[]; custoCt: number; origem: "ranking" | "surpresinha" | "manual"; contexto: string | null };`
  - `export type ViolacaoRepeticao = { ordemA: number; ordemB: number; comuns: number };`
  - `export type ListaMontada = { algoritmo: "montagem-v1"; formato: Formato; jogos: JogoMontado[]; custoCt: number; sobraCt: number; motivoSobra: "capacidade_canal" | null; situacao: "ok" | "orcamento_insuficiente" | "jogos_repetidos" | "orcamento_excedido" | "jogo_invalido"; violacoes: ViolacaoRepeticao[]; dezenasRankingUsadas: number };`
  - `export async function montarJogos(entrada: EntradaMontagem): Promise<ListaMontada>`
  - `export function dezenasEmComum(a: number[], b: number[]): number`
  - `contexto` da surpresinha = `jogo-<ordem>-<tentativa>`; publicado com a semente revelada para que F13 refaça cada jogo com `gerarSurpresinha(semente, contexto, 1, universo, dezenas.length)`.
  - Erros: `orcamento_negativo`, `dezenas_invalidas` (ranking com dezena fora do universo ou repetida), `sem_combinacoes` (1.000 tentativas seguidas rejeitadas para um mesmo jogo).
  - Consumido por F08 (Edge `processar_lista`, chamada de forma assíncrona via pg_net com o job `repedir_montagens`: candidata no fechamento e remontagem em `finalizar_conciliacao` com a mesma semente) e por F04 (`simular_jogos`, só a composição). A montagem roda na Edge; o selo, não (ver F01.3).
  - `ranking` chega já ordenado (reconciliação, item 20): um voto por participante por dezena, sem peso por cota, desempate pela chave `ranking-desempate-v1` com a semente (`chaveDesempate`, F07). Esta função não reordena o ranking.
  - Modo manual (reconciliação, item 19): a sobra do orçamento depois dos jogos manuais é completada com jogos de 6 da surpresinha.

- [ ] **Step 1: Acrescentar ao vetor e escrever o teste que falha**

Acrescentar a `vetores/montagem.json`:

```json
  "sementeHex": "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
  "listas": [
    {"nome":"surpresinha so de 6","entrada":{"formato":"so6","modoNumeros":"surpresinha","orcamentoCt":1800,"precoBaseCt":600,"maxDezenas":15,"ranking":[],"jogosManuais":[]},"esperado":{"jogos":[{"ordem":1,"dezenas":[7,15,26,35,52,59],"custoCt":600,"origem":"surpresinha","contexto":"jogo-1-0"},{"ordem":2,"dezenas":[1,34,35,47,53,56],"custoCt":600,"origem":"surpresinha","contexto":"jogo-2-0"},{"ordem":3,"dezenas":[9,20,22,31,44,57],"custoCt":600,"origem":"surpresinha","contexto":"jogo-3-0"}],"custoCt":1800,"sobraCt":0,"situacao":"ok","dezenasRankingUsadas":0,"violacoes":[]}},
    {"nome":"ranking primeiro, sobra do ranking nao usada","entrada":{"formato":"so6","modoNumeros":"sugestoes","orcamentoCt":3000,"precoBaseCt":600,"maxDezenas":15,"ranking":[10,17,23,6,41,58,3,29,44,51,2,11,19],"jogosManuais":[]},"esperado":{"jogos":[{"ordem":1,"dezenas":[6,10,17,23,41,58],"custoCt":600,"origem":"ranking","contexto":null},{"ordem":2,"dezenas":[2,3,11,29,44,51],"custoCt":600,"origem":"ranking","contexto":null},{"ordem":3,"dezenas":[9,20,22,31,44,57],"custoCt":600,"origem":"surpresinha","contexto":"jogo-3-0"},{"ordem":4,"dezenas":[11,27,28,31,40,55],"custoCt":600,"origem":"surpresinha","contexto":"jogo-4-0"},{"ordem":5,"dezenas":[7,27,43,44,46,59],"custoCt":600,"origem":"surpresinha","contexto":"jogo-5-0"}],"custoCt":3000,"sobraCt":0,"situacao":"ok","dezenasRankingUsadas":12,"violacoes":[]}},
    {"nome":"repeticao rejeitada e sorteada de novo","entrada":{"formato":"so6","modoNumeros":"sugestoes","orcamentoCt":1200,"precoBaseCt":600,"maxDezenas":15,"ranking":[1,34,35,47,53,56],"jogosManuais":[]},"esperado":{"jogos":[{"ordem":1,"dezenas":[1,34,35,47,53,56],"custoCt":600,"origem":"ranking","contexto":null},{"ordem":2,"dezenas":[9,15,28,31,35,41],"custoCt":600,"origem":"surpresinha","contexto":"jogo-2-1"}],"custoCt":1200,"sobraCt":0,"situacao":"ok","dezenasRankingUsadas":6,"violacoes":[]}},
    {"nome":"manual com cinco em comum e sobra completada","entrada":{"formato":"so6","modoNumeros":"manual","orcamentoCt":9000,"precoBaseCt":600,"maxDezenas":15,"ranking":[],"jogosManuais":[[1,2,3,4,5,6,7],[1,2,3,4,5,8,9]]},"esperado":{"jogos":[{"ordem":1,"dezenas":[1,2,3,4,5,6,7],"custoCt":4200,"origem":"manual","contexto":null},{"ordem":2,"dezenas":[1,2,3,4,5,8,9],"custoCt":4200,"origem":"manual","contexto":null},{"ordem":3,"dezenas":[9,20,22,31,44,57],"custoCt":600,"origem":"surpresinha","contexto":"jogo-3-0"}],"custoCt":9000,"sobraCt":0,"situacao":"ok","dezenasRankingUsadas":0,"violacoes":[]}},
    {"nome":"manual com seis em comum (01 8.1 repeticao)","entrada":{"formato":"so6","modoNumeros":"manual","orcamentoCt":9000,"precoBaseCt":600,"maxDezenas":15,"ranking":[],"jogosManuais":[[1,2,3,4,5,6,7],[1,2,3,4,5,6,8]]},"esperado":{"jogos":[],"custoCt":0,"sobraCt":9000,"situacao":"jogos_repetidos","dezenasRankingUsadas":0,"violacoes":[{"ordemA":1,"ordemB":2,"comuns":6}]}},
    {"nome":"manual acima do orcamento","entrada":{"formato":"so6","modoNumeros":"manual","orcamentoCt":9000,"precoBaseCt":600,"maxDezenas":15,"ranking":[],"jogosManuais":[[1,2,3,4,5,6,7,8]]},"esperado":{"jogos":[],"custoCt":0,"sobraCt":9000,"situacao":"orcamento_excedido","dezenasRankingUsadas":0,"violacoes":[]}},
    {"nome":"manual com jogo invalido","entrada":{"formato":"so6","modoNumeros":"manual","orcamentoCt":9000,"precoBaseCt":600,"maxDezenas":15,"ranking":[],"jogosManuais":[[1,2,3,4,5]]},"esperado":{"jogos":[],"custoCt":0,"sobraCt":9000,"situacao":"jogo_invalido","dezenasRankingUsadas":0,"violacoes":[]}}
  ]
```

```ts
// montagem_test.ts
const semente = vetores.sementeHex;

function conferirRegras(l: ListaMontada, orcamentoCt: number) {
  assertEquals(l.custoCt + l.sobraCt, orcamentoCt);
  assertEquals(l.jogos.reduce((s, j) => s + j.custoCt, 0), l.custoCt);
  for (let i = 0; i < l.jogos.length; i++) {
    for (let k = i + 1; k < l.jogos.length; k++) {
      assert(dezenasEmComum(l.jogos[i].dezenas, l.jogos[k].dezenas) < 6, `jogos ${i + 1} e ${k + 1}`);
    }
  }
}

for (const c of vetores.listas) {
  Deno.test(`montagem: ${c.nome}`, async () => {
    const l = await montarJogos({ ...c.entrada, sementeHex: semente } as EntradaMontagem);
    assertEquals(
      { jogos: l.jogos, custoCt: l.custoCt, sobraCt: l.sobraCt, situacao: l.situacao, dezenasRankingUsadas: l.dezenasRankingUsadas, violacoes: l.violacoes },
      c.esperado,
    );
    conferirRegras(l, c.entrada.orcamentoCt);
    for (const j of l.jogos.filter((j) => j.origem === "surpresinha")) {
      assertEquals((await gerarSurpresinha(semente, j.contexto!, 1, 60, j.dezenas.length))[0], j.dezenas);
    }
  });
}
for (const c of vetores.composicao) {
  Deno.test(`montagem completa: ${c.nome}`, async () => {
    const l = await montarJogos({ ...c.entrada, modoNumeros: "surpresinha", sementeHex: semente, ranking: [], jogosManuais: [] } as EntradaMontagem);
    assertEquals([l.custoCt, l.sobraCt, l.situacao, l.motivoSobra], [c.esperado.custoCt, c.esperado.sobraCt, c.esperado.situacao, c.esperado.motivoSobra]);
    conferirRegras(l, c.entrada.orcamentoCt);
  });
}
Deno.test("mesma entrada, mesma lista (remontagem em finalizar_conciliacao)", async () => {
  const e = { ...vetores.listas[1].entrada, sementeHex: semente } as EntradaMontagem;
  assertEquals(await montarJogos(e), await montarJogos(e));
});
Deno.test("ranking com dezena 61 é recusado", async () => {
  const e = { ...vetores.listas[1].entrada, sementeHex: semente, ranking: [61] } as EntradaMontagem;
  assertEquals((await assertRejects(() => montarJogos(e), ErroDominio)).codigo, "dezenas_invalidas");
});
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `deno test supabase/functions/_shared/dominio/montagem_test.ts`
Expected: FAIL com `does not provide an export named 'montarJogos'`.

- [ ] **Step 3: Implementar `montarJogos` e `dezenasEmComum`**

Algoritmo `montagem-v1`:

```text
se orcamento < 0: erro orcamento_negativo
modo manual:
    validar cada jogo (inteiros distintos em 1..universo, 6 <= n <= maxDezenas) senão situacao jogo_invalido
    comparar todos os pares; cada par com >= 6 em comum vira violacao {ordemA, ordemB, comuns}; havendo alguma: situacao jogos_repetidos
    soma dos custos > orcamento: situacao orcamento_excedido
    em qualquer situacao diferente de ok: jogos = [], custo 0, sobra = orcamento
    jogos manuais na ordem recebida (dezenas em ordem crescente); com o restante, jogos de 6 da surpresinha (01 §8.1)
demais modos:
    tamanhos = comporFormato(...); nenhum tamanho: situacao orcamento_insuficiente (D-13.3)
    para cada posição (ordem = 1, 2, …) com n = tamanhos[ordem-1]:
        modo sugestoes e ainda restam >= n dezenas do ranking: fatia seguinte de n dezenas, origem ranking
        senão: tentativa t = 0, 1, …: candidato = gerarSurpresinha(semente, "jogo-<ordem>-<t>", 1, universo, n)[0]
               aceitar o primeiro com < 6 dezenas em comum com todos os já aceitos; após 1000 tentativas: erro sem_combinacoes
dezenasRankingUsadas = total de dezenas vindas do ranking (fatias inteiras; a sobra menor que n não entra)
```

Comparação par a par é suficiente para o tamanho de um bolão (centenas de jogos); a indexação por combinação do 01 §8.1 fica para quando houver lote grande.

- [ ] **Step 4: Rodar e ver passar**

Run: `deno test supabase/functions/_shared/dominio`
Expected: `ok | 71 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add vetores/montagem.json supabase/functions/_shared/dominio/montagem.ts supabase/functions/_shared/dominio/montagem_test.ts
git commit -m "feat(f01): montagem dos jogos com ranking, surpresinha, manual e regra de repeticao"
```

---

### Tarefa F01.7: Conferência de acertos

**Files:**
- Create: `supabase/functions/_shared/dominio/conferencia.ts`, `vetores/conferencia.json`
- Test: `supabase/functions/_shared/dominio/conferencia_test.ts`

**Interfaces:**
- Consumes: `combinacoes` (F01.5), `ErroDominio`.
- Produces:
  - `export type Contagens = { sena: number; quina: number; quadra: number };`
  - `export function contagensPorFaixa(n: number, k: number): Contagens` — `quantidade[j] = C(k, j) × C(n − k, 6 − j)` para j em 6, 5, 4 (01 §8.3).
  - `export function conferirJogo(dezenas: number[], sorteadas: number[]): { acertos: number; faixa: "sena" | "quina" | "quadra" | null }` — `faixa` = a maior faixa com contagem positiva.
  - `export type JogoSelado = { ordem: number; dezenas: number[]; registrado: boolean };` — quem chama (F11) já passa as dezenas reais do registro vigente quando houver.
  - `export type ConferenciaJogo = { ordem: number; acertos: number; contagens: Contagens; valeParaPremio: boolean };`
  - `export function conferirLista(jogos: JogoSelado[], sorteadas: number[]): ConferenciaLista` com `ConferenciaLista = { jogos: ConferenciaJogo[]; totais: Contagens; teriaAcertado: Contagens }` — `totais` só de jogos registrados; `teriaAcertado` só dos não registrados (contribuição financeira zero, D-05).
  - Erro: `dezenas_invalidas` (sorteadas diferentes de 6 distintas em 1–60; jogo com dezena fora de 1–60, repetida, ou menos de 6).

- [ ] **Step 1: Criar o vetor e escrever o teste que falha**

`vetores/conferencia.json` (resultado 04 10 17 29 44 55 do 01 §8.3):

```json
{
  "versao": 1,
  "jogos": [
    {"nome":"jogo simples 4 acertos","dezenas":[4,10,17,29,1,2],"sorteadas":[4,10,17,29,44,55],"esperado":{"acertos":4,"contagens":{"sena":0,"quina":0,"quadra":1},"faixa":"quadra"}},
    {"nome":"jogo de 8 com 5 acertos","dezenas":[4,10,17,29,44,1,2,3],"sorteadas":[4,10,17,29,44,55],"esperado":{"acertos":5,"contagens":{"sena":0,"quina":3,"quadra":15},"faixa":"quina"}},
    {"nome":"jogo de 8 com sena","dezenas":[4,10,17,29,44,55,1,2],"sorteadas":[4,10,17,29,44,55],"esperado":{"acertos":6,"contagens":{"sena":1,"quina":12,"quadra":15},"faixa":"sena"}},
    {"nome":"correcao documentada jogo 05","dezenas":[4,10,17,22,44,55],"sorteadas":[4,10,17,29,44,55],"esperado":{"acertos":5,"contagens":{"sena":0,"quina":1,"quadra":0},"faixa":"quina"}},
    {"nome":"tres acertos nao premia","dezenas":[4,10,17,1,2,3],"sorteadas":[4,10,17,29,44,55],"esperado":{"acertos":3,"contagens":{"sena":0,"quina":0,"quadra":0},"faixa":null}}
  ],
  "lista": {"nome":"registrado e omitido (8.3)","sorteadas":[4,10,17,29,44,55],"jogos":[{"ordem":5,"dezenas":[4,10,17,22,44,55],"registrado":true},{"ordem":6,"dezenas":[4,10,17,22,44,55],"registrado":false},{"ordem":7,"dezenas":[4,10,17,29,44,1,2,3],"registrado":true}],"esperado":{"totais":{"sena":0,"quina":4,"quadra":15},"teriaAcertado":{"sena":0,"quina":1,"quadra":0}}},
  "invalidos": [
    {"nome":"sorteadas com 5 dezenas","dezenas":[1,2,3,4,5,6],"sorteadas":[1,2,3,4,5],"erro":"dezenas_invalidas"},
    {"nome":"dezena 61","dezenas":[1,2,3,4,5,61],"sorteadas":[4,10,17,29,44,55],"erro":"dezenas_invalidas"},
    {"nome":"dezena repetida","dezenas":[1,1,3,4,5,6],"sorteadas":[4,10,17,29,44,55],"erro":"dezenas_invalidas"}
  ]
}
```

```ts
// conferencia_test.ts
for (const c of vetores.jogos) {
  Deno.test(`conferência: ${c.nome}`, () => {
    assertEquals(conferirJogo(c.dezenas, c.sorteadas), { acertos: c.esperado.acertos, faixa: c.esperado.faixa });
    assertEquals(contagensPorFaixa(c.dezenas.length, c.esperado.acertos), c.esperado.contagens);
  });
}
Deno.test(`conferência da lista: ${vetores.lista.nome}`, () => {
  const r = conferirLista(vetores.lista.jogos, vetores.lista.sorteadas);
  assertEquals({ totais: r.totais, teriaAcertado: r.teriaAcertado }, vetores.lista.esperado);
  assertEquals(r.jogos.map((j) => j.valeParaPremio), [true, false, true]);
});
for (const c of vetores.invalidos) {
  Deno.test(`conferência recusa: ${c.nome}`, () => {
    assertEquals(assertThrows(() => conferirJogo(c.dezenas, c.sorteadas), ErroDominio).codigo, c.erro);
  });
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `deno test supabase/functions/_shared/dominio/conferencia_test.ts`
Expected: FAIL com `Module not found ".../conferencia.ts"`.

- [ ] **Step 3: Implementar `contagensPorFaixa`, `conferirJogo` e `conferirLista` em `conferencia.ts`**

Fórmula do 01 §8.3; `acertos` = tamanho da interseção com as sorteadas.

- [ ] **Step 4: Rodar e ver passar**

Run: `deno test supabase/functions/_shared/dominio`
Expected: `ok | 80 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add vetores/conferencia.json supabase/functions/_shared/dominio/conferencia.ts supabase/functions/_shared/dominio/conferencia_test.ts
git commit -m "feat(f01): conferencia por faixa com jogo registrado e teria acertado"
```

---

### Tarefa F01.8: Rateio (estimativa e líquido informado)

**Files:**
- Create: `supabase/functions/_shared/dominio/rateio.ts`, `vetores/rateio.json`
- Test: `supabase/functions/_shared/dominio/rateio_test.ts`

**Interfaces:**
- Consumes: `distribuirMaiorRestoDetalhado` (F01.1), `ErroDominio`.
- Produces:
  - `export type CotaRateio = { numero: number; peso: number; titularId: string };` — `titularId` é o titular no momento do sorteio (D-13.30), informado por F12.
  - `export type RateioCalculado = { estimativa: boolean; brutoCt: number | null; irCt: number | null; liquidoCt: number; parcelas: { numero: number; valorCt: number; ordemResto: number }[]; porTitular: { titularId: string; valorCt: number }[] };` — `parcelas` em ordem de número de cota; `porTitular` em ordem crescente de `titularId`.
  - `export function estimarRateio(brutoCt: number, aliquotaBp: number, cotas: CotaRateio[]): RateioCalculado` — `irCt = floor(brutoCt × aliquotaBp / 10000)`, `liquidoCt = brutoCt − irCt`, `estimativa: true`. Fonte que já publica líquido: chamar com `aliquotaBp = 0` (01 §8.4). Só exibição, rótulo "estimativa" em G03 (D-13.25).
  - `export function ratearLiquido(liquidoCt: number, cotas: CotaRateio[]): RateioCalculado` — `estimativa: false`, `brutoCt` e `irCt` nulos; é a base de `confirmar_rateio` (F12).
  - Erros: `sem_cotas_elegiveis` (lista vazia: F12 bloqueia e abre ocorrência), `total_invalido`, `aliquota_invalida` (fora de 0–10000), `pesos_invalidos`.

- [ ] **Step 1: Criar o vetor e escrever o teste que falha**

`vetores/rateio.json` (`cotasPadrao: N` = cotas 1..N, peso 1, titular `t01`…; `faixas` resume as parcelas por número de cota):

```json
{
  "versao": 1,
  "casos": [
    {"nome":"estimativa de 30% sobre o bruto","funcao":"estimarRateio","entrada":{"brutoCt":120000,"aliquotaBp":3000,"cotasPadrao":36},"esperado":{"estimativa":true,"brutoCt":120000,"irCt":36000,"liquidoCt":84000,"faixas":[{"de":1,"ate":12,"valorCt":2334},{"de":13,"ate":36,"valorCt":2333}]}},
    {"nome":"fracao de centavo na estimativa (IR truncado)","funcao":"estimarRateio","entrada":{"brutoCt":100001,"aliquotaBp":3000,"cotasPadrao":36},"esperado":{"estimativa":true,"brutoCt":100001,"irCt":30000,"liquidoCt":70001,"faixas":[{"de":1,"ate":17,"valorCt":1945},{"de":18,"ate":36,"valorCt":1944}]}},
    {"nome":"fonte ja liquida (aliquota 0)","funcao":"estimarRateio","entrada":{"brutoCt":84000,"aliquotaBp":0,"cotasPadrao":36},"esperado":{"estimativa":true,"brutoCt":84000,"irCt":0,"liquidoCt":84000,"faixas":[{"de":1,"ate":12,"valorCt":2334},{"de":13,"ate":36,"valorCt":2333}]}},
    {"nome":"exemplo da Virada, liquido informado 83999","funcao":"ratearLiquido","entrada":{"liquidoCt":83999,"cotasPadrao":36},"esperado":{"estimativa":false,"brutoCt":null,"irCt":null,"liquidoCt":83999,"faixas":[{"de":1,"ate":11,"valorCt":2334},{"de":12,"ate":36,"valorCt":2333}]}},
    {"nome":"premio grande sem perda de precisao","funcao":"ratearLiquido","entrada":{"liquidoCt":60000000001,"cotasPadrao":36},"esperado":{"estimativa":false,"brutoCt":null,"irCt":null,"liquidoCt":60000000001,"faixas":[{"de":1,"ate":25,"valorCt":1666666667},{"de":26,"ate":36,"valorCt":1666666666}]}},
    {"nome":"liquido zero","funcao":"ratearLiquido","entrada":{"liquidoCt":0,"cotasPadrao":2},"esperado":{"estimativa":false,"brutoCt":null,"irCt":null,"liquidoCt":0,"faixas":[{"de":1,"ate":2,"valorCt":0}]}},
    {"nome":"titular com as cotas 1 e 3","funcao":"ratearLiquido","entrada":{"liquidoCt":100,"cotas":[{"numero":3,"peso":1,"titularId":"a"},{"numero":1,"peso":1,"titularId":"a"},{"numero":2,"peso":1,"titularId":"b"}]},"esperado":{"estimativa":false,"brutoCt":null,"irCt":null,"liquidoCt":100,"parcelas":[{"numero":1,"valorCt":34,"ordemResto":1},{"numero":2,"valorCt":33,"ordemResto":2},{"numero":3,"valorCt":33,"ordemResto":3}],"porTitular":[{"titularId":"a","valorCt":67},{"titularId":"b","valorCt":33}]}}
  ],
  "invalidos": [
    {"nome":"sem cotas elegiveis","funcao":"ratearLiquido","entrada":{"liquidoCt":100,"cotas":[]},"erro":"sem_cotas_elegiveis"},
    {"nome":"liquido negativo","funcao":"ratearLiquido","entrada":{"liquidoCt":-1,"cotasPadrao":3},"erro":"total_invalido"},
    {"nome":"aliquota acima de 100%","funcao":"estimarRateio","entrada":{"brutoCt":1000,"aliquotaBp":10001,"cotasPadrao":3},"erro":"aliquota_invalida"}
  ]
}
```

```ts
// rateio_test.ts
const cotasPadrao = (n: number): CotaRateio[] =>
  Array.from({ length: n }, (_, i) => ({ numero: i + 1, peso: 1, titularId: `t${String(i + 1).padStart(2, "0")}` }));
const expandir = (f: { de: number; ate: number; valorCt: number }[]) =>
  f.flatMap((x) => Array.from({ length: x.ate - x.de + 1 }, () => x.valorCt));
type Caso = (typeof vetores.casos)[number] | (typeof vetores.invalidos)[number];
const calcular = (c: Caso): RateioCalculado => {
  const cotas = c.entrada.cotas ?? cotasPadrao(c.entrada.cotasPadrao);
  return c.funcao === "estimarRateio"
    ? estimarRateio(c.entrada.brutoCt, c.entrada.aliquotaBp, cotas)
    : ratearLiquido(c.entrada.liquidoCt, cotas);
};

for (const c of vetores.casos) {
  Deno.test(`rateio: ${c.nome}`, () => {
    const r = calcular(c);
    assertEquals([r.estimativa, r.brutoCt, r.irCt, r.liquidoCt], [c.esperado.estimativa, c.esperado.brutoCt, c.esperado.irCt, c.esperado.liquidoCt]);
    if (c.esperado.faixas) assertEquals(r.parcelas.map((p) => p.valorCt), expandir(c.esperado.faixas));
    if (c.esperado.parcelas) assertEquals(r.parcelas, c.esperado.parcelas);
    if (c.esperado.porTitular) assertEquals(r.porTitular, c.esperado.porTitular);
    assertEquals(r.parcelas.reduce((s, p) => s + p.valorCt, 0), r.liquidoCt);
    assertEquals(r.porTitular.reduce((s, p) => s + p.valorCt, 0), r.liquidoCt);
  });
}
for (const c of vetores.invalidos) {
  Deno.test(`rateio recusa: ${c.nome}`, () => {
    assertEquals(assertThrows(() => calcular(c), ErroDominio).codigo, c.erro);
  });
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `deno test supabase/functions/_shared/dominio/rateio_test.ts`
Expected: FAIL com `Module not found ".../rateio.ts"`.

- [ ] **Step 3: Implementar `estimarRateio` e `ratearLiquido` em `rateio.ts`**

Ordenar as cotas por número, chamar `distribuirMaiorRestoDetalhado(liquido, pesos, numeros)`, montar `parcelas` e somar por `titularId`. IR estimado em `BigInt` e truncado nos centavos (reconciliação, item 21; o 01 só diz que a fração "só afeta a estimativa").

- [ ] **Step 4: Rodar e ver passar**

Run: `deno test supabase/functions/_shared/dominio`
Expected: `ok | 90 passed | 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add vetores/rateio.json supabase/functions/_shared/dominio/rateio.ts supabase/functions/_shared/dominio/rateio_test.ts
git commit -m "feat(f01): rateio estimado e pelo liquido informado com maior resto"
```

---

### Tarefa F01.9: Port Dart — JCS e SHA-256

**Files:**
- Create: `app/lib/dominio/verificacao/erro_verificacao.dart`, `app/lib/dominio/verificacao/jcs.dart`, `app/lib/dominio/verificacao/hash.dart`
- Test: `app/test/dominio/verificacao/vetores.dart` (leitor), `app/test/dominio/verificacao/jcs_test.dart`

**Interfaces:**
- Consumes: `vetores/jcs.json` (F01.2); `package:crypto` (F00.4).
- Produces:
  - `class ErroVerificacao implements Exception { final String codigo; const ErroVerificacao(this.codigo); }` — mesmos códigos do TS.
  - `String canonicalizar(Object? valor)` — aceita `null`, `bool`, `int` em ±(2^53−1), `String`, `List`, `Map<String, dynamic>`; `double` sempre recusado (`numero_nao_inteiro`); surrogate sozinho → `texto_invalido`; outro tipo → `valor_invalido`. Chaves ordenadas por `String.compareTo` (unidades UTF-16, igual ao JS).
  - `String sha256Hex(Object texto)` — `String` (UTF-8) ou `List<int>`; síncrono.
  - `Map<String, dynamic> lerVetor(String nome)` (só nos testes): `jsonDecode(File('../vetores/$nome.json').readAsStringSync())`; `flutter test` roda com diretório atual `app/`.

- [ ] **Step 1: Escrever o teste que falha**

```dart
// app/test/dominio/verificacao/jcs_test.dart
void main() {
  final v = lerVetor('jcs');
  for (final c in v['casos'] as List) {
    test('jcs: ${c['nome']}', () {
      final canonico = canonicalizar(c['entrada']);
      expect(canonico, c['canonico']);
      expect(sha256Hex(canonico), c['sha256']);
    });
  }
  for (final c in v['invalidos'] as List) {
    test('jcs recusa: ${c['nome']}', () {
      expect(() => canonicalizar(c['entrada']),
          throwsA(isA<ErroVerificacao>().having((e) => e.codigo, 'codigo', c['erro'])));
    });
  }
  test('sha256 de texto e de bytes', () {
    expect(sha256Hex('abc'), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    expect(sha256Hex([0x61, 0x62, 0x63]), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    expect(sha256Hex('é'), '4a99557e4033c3539de2eb65472017cad5f9557f7a0625a09f1c3f6e2ba69c4c');
  });
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/dominio/verificacao/jcs_test.dart`
Expected: FAIL com `Target of URI doesn't exist: 'package:cota_certa/dominio/verificacao/jcs.dart'`.

- [ ] **Step 3: Implementar `canonicalizar` e `sha256Hex`**

Mesmas regras de escape do F01.2, escritas à mão (não usar `jsonEncode`, cujo escape não é garantido igual ao JCS). `sha256.convert(bytes).toString()`.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/dominio/verificacao app/test/dominio/verificacao
git commit -m "feat(f01): port dart de jcs e sha256 com os mesmos vetores"
```

---

### Tarefa F01.10: Port Dart — selo, compromisso e surpresinha

**Files:**
- Create: `app/lib/dominio/verificacao/selo.dart`, `app/lib/dominio/verificacao/semente.dart`
- Test: `app/test/dominio/verificacao/selo_test.dart`, `app/test/dominio/verificacao/semente_test.dart`

**Interfaces:**
- Consumes: `canonicalizar`, `sha256Hex`, `ErroVerificacao` (F01.9); `vetores/selo.json`, `vetores/semente.json`, `vetores/montagem.json`.
- Produces (usados por F13 em F05 "Refaça o sorteio" e `/v/CODIGO`; só verificação: o selo oficial vem do banco, `selar_lista` da F08, e este port precisa dar o mesmo `C028-3EBE` do vetor):
  - `class JogoParaSelo { final int ordem; final List<int> dezenas; final int custoCt; }`
  - `class ListaParaSelo { final String bolaoId; final int concurso; final int configVersao; final String formato; final String seladaEm; final List<JogoParaSelo> jogos; factory ListaParaSelo.fromJson(Map<String, dynamic> j); }` — mesmas chaves camelCase do vetor.
  - `class SeloCalculado { final String versao; final String canonico; final String hashHex; final String codigoPublico; }`
  - `SeloCalculado calcularSelo(ListaParaSelo lista)`
  - `String compromissoSemente(String bolaoId, String sementeHex)`
  - `List<List<int>> gerarSurpresinha(String sementeHex, String contexto, int quantidade, {int universo = 60, int dezenas = 6})`
  - Mesmos erros: `lista_invalida`, `data_invalida`, `semente_invalida`, `parametro_invalido`.

- [ ] **Step 1: Escrever os testes que falham**

```dart
// selo_test.dart
for (final c in lerVetor('selo')['casos'] as List) {
  test('selo: ${c['nome']}', () {
    final s = calcularSelo(ListaParaSelo.fromJson(c['entrada']));
    final e = c['esperado'];
    expect([s.versao, s.canonico, s.hashHex, s.codigoPublico],
        [e['versao'], e['canonico'], e['hashHex'], e['codigoPublico']]);
  });
}
```

```dart
// semente_test.dart
final v = lerVetor('semente');
for (final c in v['compromisso'] as List) {
  test('compromisso: ${c['nome']}', () {
    expect(compromissoSemente(c['entrada']['bolaoId'], c['entrada']['sementeHex']), c['esperado']);
  });
}
for (final c in v['surpresinha'] as List) {
  test('surpresinha: ${c['nome']}', () {
    final e = c['entrada'];
    expect(gerarSurpresinha(e['sementeHex'], e['contexto'], e['quantidade'],
        universo: e['universo'] ?? 60, dezenas: e['dezenas'] ?? 6), c['esperado']);
  });
}
for (final c in v['invalidos'] as List) {
  test('semente recusa: ${c['nome']}', () {
    expect(() => gerarSurpresinha(c['entrada']['sementeHex'], 'x', 1),
        throwsA(isA<ErroVerificacao>().having((e) => e.codigo, 'codigo', c['erro'])));
  });
}
// "Refaça o sorteio": cada jogo da surpresinha montado no TS é reproduzido no Dart
final m = lerVetor('montagem');
for (final l in m['listas'] as List) {
  for (final j in (l['esperado']['jogos'] as List).where((j) => j['origem'] == 'surpresinha')) {
    test('refaz ${l['nome']} jogo ${j['ordem']}', () {
      final d = (j['dezenas'] as List).cast<int>();
      expect(gerarSurpresinha(m['sementeHex'], j['contexto'], 1, dezenas: d.length).single, d);
    });
  }
}
```

- [ ] **Step 2: Rodar e ver falhar**

Run: `cd app && flutter test test/dominio/verificacao`
Expected: FAIL com `Target of URI doesn't exist: 'package:cota_certa/dominio/verificacao/selo.dart'`.

- [ ] **Step 3: Implementar `calcularSelo`, `compromissoSemente` e `gerarSurpresinha`**

Mesmo objeto canônico do F01.3 e mesmo algoritmo `sorteio-v1` do F01.4 (bloco = `sha256.convert(utf8.encode(canonicalizar(['sorteio-v1', semente, contexto, c]))).bytes`). Tudo síncrono.

- [ ] **Step 4: Rodar e ver passar**

Run: `cd app && flutter analyze && flutter test`
Expected: `No issues found!` e `All tests passed!` (inclui os 4 selos, 5 surpresinhas e os 8 jogos de surpresinha de `montagem.json`).

- [ ] **Step 5: Commit**

```bash
git add app/lib/dominio/verificacao app/test/dominio/verificacao
git commit -m "feat(f01): port dart do selo, compromisso e surpresinha com vetores compartilhados"
```

---

## Critério de pronto da fase

- `deno fmt --check && deno lint && deno test supabase/functions/_shared/dominio` → `ok | 90 passed | 0 failed` (o número exato pode variar se um teste for dividido; nenhum pode falhar nem ser ignorado).
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`, incluindo os testes de `test/dominio/verificacao/` sobre `../vetores/`.
- `supabase test db` continua `All tests successful.` (o selo `C028-3EBE` também é recomputado no banco, F00.2; na F08 o pgTAP de `interno.canonico_lista_v1` obriga o mesmo vetor, e esse cálculo do banco é o selo oficial).
- Os vetores de ouro trazem, com os valores do 01: 166 jogos / 99.600 / sobra 400; 150 / 90.000 / 0; C(8,6) = 28 e 16.800; 500 → zero jogos; selo `C028-3EBE` às 23:04 UTC; 1 quadra; 3 quinas e 15 quadras; 1 sena, 12 quinas e 15 quadras; jogo 05 com 1 quina e "teria acertado" sem registro; 600 em 36 cotas → 1–24 com 17 e 25–36 com 16; 83.999 em 36 → 1–11 com 2.334; 100 em 3 → 34, 33, 33 e titulares 67 e 33; estimativa 120.000 → IR 36.000 → 84.000.
- CI verde nos três jobs.

## Riscos e pontos de atenção

- **Vetores são contrato.** Os valores de surpresinha, compromisso, entrada e montagem foram calculados com uma implementação de referência independente do algoritmo descrito aqui. Se o TS ou o Dart divergir, o erro está no código, não no vetor; mudar o algoritmo exige `sorteio-v2`/`montagem-v2` e vetores novos, porque bolões já publicados guardam o compromisso.
- **Regras de formato** (reconciliação, item 18: `equilibrado` = metade do orçamento em jogos de 8, ou 7 se não couber; `concentrado` = três quartos em um jogo de cada tamanho do maior ao 7; resto em jogos de 6; sobra menor que um jogo não entra). Batem com o canvas E02 para 90.000 (D-14.1 pede fixar antes de programar). O Gava ainda pode revisar antes de F08.
- **Ranking em fatias inteiras.** Sugestões viram jogos de n dezenas na ordem do ranking; a sobra menor que n não entra (no exemplo, a dezena 19). E02 mostra "N dezenas sugeridas usadas" com `dezenasRankingUsadas`. A formação do ranking (um voto por participante por dezena, sem peso por cota) e o desempate pela chave `ranking-desempate-v1` com a semente (L-35, reconciliação item 20) são da F07; aqui o ranking já chega ordenado.
- **Modo manual completa a sobra com surpresinha** (01 §8.1 e reconciliação, item 19). Se o Gava preferir sobra parada no modo "Eu escolho", muda só esse ramo (com `montagem-v2`).
- **`montarJogos` é assíncrona** (`Promise<ListaMontada>`, reconciliação item 16) por causa do `crypto.subtle`; testes e chamadores usam `await`.
- **Banco × domínio (reconciliação, item 15).** O selo oficial é calculado no banco, em `selar_lista` (F08), por `interno.canonico_lista_v1` + `digest`, na mesma transação do estado e do evento; a Edge não entrega o texto canônico. O `calcularSelo` do TS e o do Dart só verificam, e os três ficam presos ao mesmo vetor `C028-3EBE` (pgTAP na F08, `selo_test.ts` aqui, `selo_test.dart` na F01.10). A montagem continua na Edge `processar_lista`. O compromisso da semente tem forma SQL simples (só UUID e hex), dada em F01.4 para F04. A cadeia de `evento_auditoria` usa `interno.evento_canonico` (F02) e não usa este módulo; se F13 precisar verificá-la no app, acrescentar o canônico com vetor novo. O hash dos combinados (item 5) é `interno.jcs` no banco (F02), não este módulo; se o app precisar conferi-lo, usa `canonicalizar` com os mesmos vetores de `jcs.json`.
- **IR estimado truncado nos centavos** (reconciliação, item 21): 100.001 → IR 30.000; só afeta a estimativa (D-13.25).
- **Datas.** O sorteio da Virada 2026 é em 31/12/2026 (nunca 01/01). Os vetores só trazem o horário do selo (30/12 23:04 UTC); o seed de desenvolvimento (F02) usa 31/12 20:00 e concurso 0 até a F17 confirmar.
- **Dart na Web.** `int` vira número do JS no build Web; os valores do domínio (dezenas, centavos de uma lista, contador) ficam muito abaixo de 2^53. O rateio não foi portado para Dart (G03 mostra o que o servidor calculou).
