# F13 — Transparência e verificação: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Objetivo:** dar aos membros a tela de transparência (linha do tempo, fotos, caixa do bolão e histórico encadeado como seções de F04) e a qualquer pessoa, sem conta, a verificação pública de uma cota ou de uma lista selada, com o bloco "Refaça o sorteio você mesmo" rodando no navegador com o port Dart do domínio.

**Depende de:** F01 (port Dart em `app/lib/dominio/verificacao/`: `canonicalizar`, `sha256Hex`, `calcularSelo`, `gerarSurpresinha`; vetores em `vetores/`), F12 (rateio e repasses para o caixa e os atrasos), F05 (`verificacao_cota`, prévia Open Graph de `/b/CODIGO`, limitador de consultas por IP), F08 (`lista_jogos`, semente revelada, dados de reprodução), F09 (`registro_jogo`, `registro_nao_declarado_em`), F10 (`bilhete`, `arquivo`, carimbo, políticas do Storage).

**Entrega:** RPC `ler_transparencia` (linha do tempo, fotos, caixa, histórico, sinais de atraso e de registro não declarado); Edge `verificar_cota` e `verificar_lista`; `compromissoSemente` e `refazerSorteio` em Dart; telas F04 (`/bolao/:id/transparencia`, `/bolao/:id/caixa`, `/bolao/:id/historico`) e F05 (`/v/:codigo`, `/verificar`); dados da prévia Open Graph de `/v/CODIGO` (a injeção no HTML é da F17.6).

**Decisões aplicadas:** D-13.7 (caixa e histórico são seções de F04), D-13.4 ("registro não declarado" visível a todos, inclusive na verificação pública), D-14.7 / L-52 (visitante sem conta vê só contagem, nunca nomes), D-14.1 / L-42 (estado claro para cota não paga, inativa ou que ficou de fora), D-14.1 / L-24 (códigos com entropia e limite de consultas), D-14.6 (JCS + SHA-256, versão no selo), D-13.12 (compromisso publicado na publicação, semente revelada no selo), D-14.7 (atraso do rateio visível na transparência), D-13.8 (origem da foto e horário do servidor), D-14.3 (sem telefone na transparência).

**Telas:** F04 (Transparência, com seções "Caixa do bolão" e "Histórico completo"), F05 (Verificação pública).

**Convenções da reconciliação (plano mestre, valem sobre o texto abaixo):**
- Funções `security definer` com `set search_path = ''` e objetos qualificados; `ler_transparencia` e `ler_historico` levam o comentário `rpc:autenticado`; `interno.verificacao_por_*` e `interno.caixa_bolao` não têm acesso do cliente.
- Papel do bolão: `coorganizador`.
- O selo é calculado **no banco** pela F08 (`selar_lista` com `interno.canonico_lista_v1` + `digest`); a `canonica` publicada é a saída de `interno.canonico_lista_v1`. Esta fase só lê e verifica, em TS e Dart, pelo mesmo vetor `C028-3EBE`.
- A cadeia do histórico se verifica com a fórmula da F02: `hash = sha256(hash_anterior || interno.evento_canonico(evento))`.
- Limite de consultas por IP: `interno.consumir_limite` / `interno.limite_tentativa` da F05.
- Prévia Open Graph de `/b` e `/v`: Cloudflare Pages Functions da F17.6 (`hospedagem/functions/v/[codigo].ts`); esta fase entrega só os dados da prévia pela Edge.
- Testes de banco: apoio comum no esquema `testes` (F02); cenários em `supabase/tests/database/_apoio/F13_cenarios.psql` (inclui `_apoio/F11_cenarios.psql`), incluídos com `\ir`. Migrações `13NN_<assunto>.sql`.
- Sorteio da Virada em 31/12/2026 (nunca 01/01).

## Foco de revisão

- Código de verificação inventado ou de cota liberada: "Código não encontrado. Confira se digitou certo." ou "Esta cota não está ativa", sem revelar se o bolão existe.
- Dois selos com o mesmo código curto: a verificação nunca valida só pelo prefixo; mostra as opções com hash completo.
- Semente revelada que não bate com o compromisso: a tela diz que não confere, em vez de esconder o resultado.
- Visitante sem conta chamando `ler_transparencia` direto pela API: `sem_permissao`.
- Payload público com nome, telefone, valor da cota ou URL de foto: proibido; teste varre o JSON.

---

### Tarefa F13.1: `ler_transparencia` — linha do tempo, fotos e sinais

**Files:**
- Create: `supabase/migrations/1301_ler_transparencia.sql`
- Create: `supabase/tests/database/_apoio/F13_cenarios.psql` (inclui `_apoio/F11_cenarios.psql`; acrescenta o cenário `montado_nao_declarado` se a F11 não tiver)
- Test: `supabase/tests/database/F13_transparencia.test.sql`

**Interfaces:**
- Consumes: `public.exigir_papel` (F02); `evento_auditoria` (F02); `bilhete`, `arquivo`, `carimbo_tempo` (F10); `registro_jogo` (F09); `rateio`, `premio_participante` (F12); fábrica `testes.cenario_bolao` (F11.1).
- Produces: `public.ler_transparencia(p_bolao_id uuid) returns jsonb` — membros (`organizador`, `coorganizador`, `participante`); visitante ou não membro → `sem_permissao`.

```json
{"estado_bolao": "registrado",
 "alertas": {"registro_nao_declarado": false, "rateio_atrasado": false, "repasses_atrasados": 0, "cancelado_motivo": null},
 "linha_do_tempo": [
   {"marco": "compromisso_semente", "em": "...", "dados": {"compromisso_hex": "..."}},
   {"marco": "fechamento", "em": "..."},
   {"marco": "fim_conciliacao", "em": "...", "dados": {"cotas_entraram": 36, "cotas_ficaram_de_fora": 2}},
   {"marco": "lista_selada", "em": "...", "dados": {"codigo_publico": "C028-3EBE", "origem": "manual|automatica"}},
   {"marco": "registro", "em": "...", "dados": {"registrados": 149, "nao_registrados": 1, "devolucao_devida_ct": 600, "devolucao_registrada_ct": 0}},
   {"marco": "fotos", "em": "...", "dados": {"no_prazo": 30, "depois_encerramento": 0, "depois_sorteio": 0}},
   {"marco": "sorteio", "em": "...", "dados": {"estado_resultado": "oficial"}},
   {"marco": "rateio", "em": "...", "dados": {"recebido_ct": 83999, "diferenca_ct": -1, "justificativa": "..."}}],
 "fotos": [{"bilhete_id", "arquivo_id", "redigido": true, "hash_hex", "recebido_em", "classificacao", "origem_captura", "carimbo": "pendente|carimbado"}]}
```

- Regras: marcos só aparecem quando aconteceram; antes do fechamento a lista traz `{"marco":"fechamento","previsto_em": …}` (tela "Aguardando fechamento em 30/12 18:00"). `fotos` devolve o arquivo redigido para participante e o original para organizador e co-organizador (D-13.7, D-13.8, reconciliação, item 34; a URL assinada é pedida pelo app ao Storage, que aplica as políticas da F10). `registro_nao_declarado` = `bolao.registro_nao_declarado_em` preenchido (D-13.4). `rateio_atrasado` = bolão `sorteado` premiado sem rateio confirmado depois de `prazo_repasse_dias` da aplicação do resultado oficial (D-14.7). `repasses_atrasados` = repasses `a_pagar` vencidos (D-13.29), só a contagem. Sem telefone, chave Pix, comprovante de pagamento ou situação individual de quem não pagou.
- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
\ir _apoio/F13_cenarios.psql
select plan(7);
select testes.cenario_bolao('montado_nao_declarado', testes.jogos_virada(), '{}') \gset b_
select testes.entrar_como(testes.perfil('visitante'));
select throws_ok(format($$ select public.ler_transparencia(%L) $$, :'b_cenario_bolao'), 'P0001', 'sem_permissao');
select testes.entrar_como(testes.participante_de(:'b_cenario_bolao'));
select is((public.ler_transparencia(:'b_cenario_bolao')->'alertas'->>'registro_nao_declarado'), 'true',
  'registro não declarado visível a participante');
select ok(public.ler_transparencia(:'b_cenario_bolao')::text !~ '\+55', 'sem telefone');
select is((select count(*) from jsonb_array_elements(public.ler_transparencia(:'b_cenario_bolao')->'fotos') f
           where (f->>'redigido')::bool = false), 0::bigint, 'participante só vê foto redigida');
select testes.entrar_como(testes.coorganizador_de(:'b_cenario_bolao'));
select is((public.ler_transparencia(:'b_cenario_bolao')->'alertas'->>'registro_nao_declarado'), 'true');
select is((select count(*) from jsonb_array_elements(public.ler_transparencia(:'b_cenario_bolao')->'fotos') f
           where (f->>'redigido')::bool = true), 0::bigint, 'co-organizador vê o original (D-13.7, item 34)');
select testes.entrar_como(testes.organizador_de(:'b_cenario_bolao'));
select ok(jsonb_path_exists(public.ler_transparencia(:'b_cenario_bolao'), '$.linha_do_tempo[*] ? (@.marco == "lista_selada")'));
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar** — `supabase db reset && supabase test db` → FAIL (`function ler_transparencia does not exist`).
- [ ] **Step 3: Implementar `public.ler_transparencia`** (linha do tempo, fotos, alertas); as seções `caixa` e `historico` entram nas F13.2 e F13.3.
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f13): ler_transparencia com linha do tempo e alertas"`

---

### Tarefa F13.2: Seção "Caixa do bolão"

**Files:**
- Create: `supabase/migrations/1302_caixa_bolao.sql` (nova função e `create or replace` de `ler_transparencia` para incluir a seção `caixa`)
- Test: `supabase/tests/database/F13_caixa.test.sql`

**Interfaces:**
- Consumes: `fechamento` (`total_pago_ct`, `taxas_dedutiveis_ct`, `orcamento_ct`), `lista_jogos` (`custo_ct`, `sobra_ct`) (F08); `registro_jogo.custo_real_ct` (F09); `ajuste_cota` (F06, devoluções devidas e registradas); `rateio`, `premio_participante` (F12).
- Produces: `interno.caixa_bolao(p_bolao_id uuid) returns jsonb` e a chave `caixa` em `ler_transparencia`:

```json
{"entradas_ct": 90000, "taxas_ct": 0, "orcamento_ct": 90000,
 "custo_planejado_ct": 90000, "custo_registrado_ct": 89400, "sobra_ct": 0,
 "devolucoes": {"devido_ct": 600, "registrado_ct": 0, "itens": 36},
 "premio": {"recebido_ct": 83999, "repassado_ct": 0, "confirmado_ct": 0, "a_pagar_ct": 83999},
 "linhas": [{"tipo": "entrada|taxa|custo|devolucao|premio|repasse", "descricao": "...", "valor_ct": 90000, "em": "..."}]}
```

- Regras: cada total é a soma das `linhas` do mesmo tipo (a tela pode refazer a conta). Valores individuais de devolução e de repasse não aparecem para participantes, só totais (o próprio valor fica em F02/G05). A sobra do orçamento fica separada do prêmio (D-13.21).
- [ ] **Step 1: Escrever o teste que falha** — cenário de 36 cotas × 2.500 com 150 jogos simples, 149 registrados e um declarado não registrado: `entradas_ct = 90000`, `custo_planejado_ct = 90000`, `sobra_ct = 0`, `custo_registrado_ct = 89400`, `devolucoes.devido_ct = 600`; soma das `linhas` de tipo `entrada` = `entradas_ct`; para participante, nenhuma linha de devolução traz `nome_curto`.
- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` → FAIL.
- [ ] **Step 3: Implementar `interno.caixa_bolao`** e incluir em `ler_transparencia`.
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f13): secao caixa do bolao"`

---

### Tarefa F13.3: Seção "Histórico completo" (log encadeado paginado)

**Files:**
- Create: `supabase/migrations/1303_historico.sql`
- Test: `supabase/tests/database/F13_historico.test.sql`

**Interfaces:**
- Consumes: `evento_auditoria` (`seq`, `tipo`, `ator_ref`, `ocorrido_em`, `dados_publicaveis`, `hash_anterior`, `hash`) (F02); `bolao_papel` para o papel do ator.
- Produces: `public.ler_historico(p_bolao_id uuid, p_antes_seq bigint default null, p_limite int default 50) returns jsonb` = `{"eventos": [{"seq","tipo","papel_ator": "organizador|coorganizador|participante|servico|equipe","ocorrido_em","dados","hash_hex","hash_anterior_hex"}], "proximo_antes_seq": bigint | null}`. Membros; `p_limite` entre 1 e 200 (`limite_invalido`). Mostra o papel do ator, nunca o id nem o nome. Nome novo: o catálogo do 01 só cita `ler_transparencia`; o histórico paginado ficou em RPC própria para não carregar a cadeia inteira junto com a tela.
- Regra da cadeia (reconciliação, item 4): cada `hash_hex` = `sha256(hash_anterior || interno.evento_canonico(evento))`, a mesma fórmula de `registrar_evento` (F02); esta RPC não recalcula, só expõe, e o teste recalcula.
- [ ] **Step 1: Escrever o teste que falha** — (a) 120 eventos: primeira página com 50, `proximo_antes_seq` = seq do 50º; segunda página continua sem repetir; (b) `hash_anterior_hex` do evento `seq = n` é igual a `hash_hex` do `seq = n − 1`; (c) nenhum `ator_ref` no JSON; (d) não membro → `sem_permissao`; (e) para todo evento da página, `encode(extensions.digest(hash_anterior || convert_to(interno.evento_canonico(e), 'UTF8'), 'sha256'), 'hex') = hash_hex` (ajustar a conversão ao tipo que `interno.evento_canonico` devolve na F02).
- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` → FAIL.
- [ ] **Step 3: Implementar `public.ler_historico`.**
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f13): historico encadeado paginado"`

---

### Tarefa F13.4: Dados públicos de verificação no banco

**Files:**
- Create: `supabase/migrations/1304_verificacao_publica.sql`
- Test: `supabase/tests/database/F13_verificacao_publica.test.sql`

**Interfaces:**
- Consumes: `verificacao_cota` (`token_hash`, `revogado_em`) (F05); `cota`, `reserva`, `pagamento` (F05/F06); `cota_elegivel` (F08); `lista_jogos` (`hash`, `codigo_publico`, `selada_em`, `semente_revelada`, `versao`), `jogo`, `bolao.compromisso_semente`, `fechamento.algoritmo_versao` e os dados de reprodução que a F08 grava para a surpresinha (contexto e ordem de cada jogo gerado); `bilhete.classificacao` (F10).
- Produces (execute só `service_role`; quem chama é a Edge):
  - `interno.verificacao_por_token(p_token_hash bytea) returns jsonb` — `null` se não existe.
  - `interno.verificacao_por_selo(p_codigo_publico text, p_hash_hex text default null) returns jsonb` — com `p_hash_hex`, uma lista; só com o código, `{"ambiguo": true, "opcoes": [{"hash_hex","concurso","selada_em"}]}` quando há mais de uma.
  - Forma pública (comum aos dois, sem nome do titular, telefone, valores da cota ou fotos):

```json
{"cota": null | {"numero": 7, "total_cotas": 36,
                 "situacao": "paga_incluida|reservada_nao_paga|ficou_de_fora|inativa"},
 "bolao": {"nome": "Bolão da Firma", "concurso": 3100, "estado": "registrado",
           "cotas_pagas": 36, "registro_nao_declarado": false},
 "fotos_no_prazo": 30,
 "lista": null | {"codigo_publico": "C028-3EBE", "hash_hex": "c0283ebe…", "selada_em": "2026-12-30T23:04:00Z",
                  "canonica": "{\"bolao_id\":…,\"v\":\"lista-v1\"}"},
 "semente": {"compromisso_hex": "…", "compromisso_em": "…", "revelada_hex": null | "…"},
 "reproducao": null | {"algoritmo_versao": "…", "bolao_id": "…",
                       "surpresinha": [{"contexto": "…", "quantidade": 3, "ordens": [3, 9, 12]}]}}
```

- Regras: `situacao` por L-42: paga e elegível → `paga_incluida`; reservada sem pagamento confirmado antes do fechamento → `reservada_nao_paga`; sem pagamento confirmado ao fim de `conciliacao_ate` → `ficou_de_fora`; token revogado, cota liberada ou reembolsada → `inativa`. `cotas_pagas` é só a contagem (D-14.7). `canonica` é o texto exato que gerou o hash: a saída de `interno.canonico_lista_v1` gravada pela F08 em `selar_lista` (inclui `custo_ct` dos jogos, necessário para refazer o selo, mas nenhum dado pessoal); o teste confere `encode(extensions.digest(canonica, 'sha256'), 'hex') = hash_hex`. Antes do selo, `lista` e `semente.revelada_hex` vêm `null`.
- [ ] **Step 1: Escrever o teste que falha** — (a) token de cota paga → `situacao = paga_incluida`; (b) token revogado por transferência → `inativa`; (c) cota sem pagamento depois de `finalizar_conciliacao` → `ficou_de_fora`; (d) bolão com `registro_nao_declarado_em` → `bolao.registro_nao_declarado = true`; (e) o texto do JSON não contém o `nome_curto` nem o `nome` de nenhum participante do cenário, nem `valor_ct`; (f) dois selos com o mesmo `codigo_publico` → `ambiguo = true` com 2 opções; com `p_hash_hex` → uma lista.
- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` → FAIL.
- [ ] **Step 3: Implementar** as duas funções.
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f13): dados publicos de verificacao de cota e lista"`

---

### Tarefa F13.5: Edge `verificar_cota` e `verificar_lista`

**Files:**
- Create: `supabase/functions/verificar_cota/index.ts`
- Create: `supabase/functions/verificar_lista/index.ts`
- Create: `supabase/functions/_shared/infra/verificacao_publica.ts`
- Test: `supabase/functions/_shared/infra/verificacao_publica_test.ts`

**Interfaces:**
- Consumes: `sha256Hex` (F01); `interno.verificacao_por_token`, `interno.verificacao_por_selo` (F13.4); o limitador de consultas por IP da F05 (`interno.consumir_limite(p_chave text, p_maximo int, p_janela interval) returns boolean` sobre `interno.limite_tentativa`), com chave `v:<ip>` (L-24).
- Produces:
  - `normalizarCodigoCota(entrada: string): string | null` — aceita `K7Q2…`, `cotacerta.app/v/K7Q2…` e `CC-FIRMA26-07-K7Q2…`, devolve o token no formato da F05 ou `null`.
  - `normalizarCodigoSelo(entrada: string): { codigo: string; hashHex: string | null } | null` — aceita `C028-3EBE`, `c0283ebe` e o hash completo de 64 hex.
  - `verificar_cota`: `GET ?codigo=…` sem JWT (publicada com `verify_jwt = false`); `200` com a forma pública; `404 {"codigo":"codigo_nao_encontrado"}` para código inválido ou inexistente (mesma resposta, sem distinguir); `429 {"codigo":"limite_excedido"}`. Cabeçalho `Cache-Control: no-store`.
  - `verificar_lista`: `GET ?codigo=…[&hash=…]`, mesmas respostas, mais `200 {"ambiguo": true, "opcoes": […]}`.
- [ ] **Step 1: Escrever o teste que falha**

```ts
import { assertEquals } from "jsr:@std/assert";
import { normalizarCodigoCota, normalizarCodigoSelo } from "./verificacao_publica.ts";

Deno.test("aceita código de selo curto, sem hífen e hash completo", () => {
  assertEquals(normalizarCodigoSelo("C028-3EBE"), { codigo: "C028-3EBE", hashHex: null });
  assertEquals(normalizarCodigoSelo("c0283ebe"), { codigo: "C028-3EBE", hashHex: null });
  const h = "c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541";
  assertEquals(normalizarCodigoSelo(h), { codigo: "C028-3EBE", hashHex: h });
  assertEquals(normalizarCodigoSelo("ZZZZ-0000"), null);
});
Deno.test("extrai o token da URL e do código impresso", () => {
  assertEquals(normalizarCodigoCota("https://cotacerta.app/v/K7Q2"), normalizarCodigoCota("K7Q2"));
  assertEquals(normalizarCodigoCota("CC-FIRMA26-07-K7Q2"), normalizarCodigoCota("K7Q2"));
  assertEquals(normalizarCodigoCota("   "), null);
});
```

  (Os exemplos `K7Q2` são do canvas; o teste usa um token no formato real da F05.)
- [ ] **Step 2: Rodar e ver falhar** — `deno test supabase/functions/_shared/infra/verificacao_publica_test.ts` → FAIL (`Module not found`).
- [ ] **Step 3: Implementar** `verificacao_publica.ts` e as duas Edge.
- [ ] **Step 4: Rodar e ver passar** — `deno test supabase/functions/_shared/infra/verificacao_publica_test.ts` → `ok | 2 passed | 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat(f13): edge verificar_cota e verificar_lista"`

---

### Tarefa F13.6: "Refaça o sorteio" em Dart

**Files:**
- Create: `app/lib/dominio/verificacao/compromisso.dart`
- Create: `app/lib/dominio/verificacao/refazer_sorteio.dart`
- Test: `app/test/dominio/verificacao/refazer_sorteio_test.dart`

**Interfaces:**
- Consumes: `canonicalizar`, `sha256Hex`, `calcularSelo`, `gerarSurpresinha` do port Dart (F01); vetores de semente e selo da F01 em `vetores/` (o mesmo vetor `C028-3EBE` que o pgTAP da F08 obriga no `selar_lista`).
- Produces:
  - `Future<String> compromissoSemente(String bolaoId, String sementeHex)` — mesma fórmula do `semente.ts` da F01, testada pelo mesmo vetor.
  - `class ResultadoRefazer { final bool compromissoConfere; final bool seloConfere; final List<JogoConferido> jogos; final String? codigoCalculado; }`, `class JogoConferido { final int ordem; final bool igual; }`.
  - `Future<ResultadoRefazer> refazerSorteio(DadosVerificacao dados)` — (1) `compromissoSemente(bolaoId, revelada) == compromisso_hex`; (2) para cada item de `reproducao.surpresinha`, `gerarSurpresinha(revelada, contexto, quantidade)` e compara o k-ésimo jogo gerado com o jogo selado de `ordens[k]` (dezenas da `canonica`); (3) `sha256Hex(canonica) == hash_hex` e `codigoCalculado` = 8 primeiros hex em `XXXX-XXXX`. Sem semente revelada → `compromissoConfere = false`, `jogos = []`, só o selo é conferido.
  - `class DadosVerificacao` com `fromJson` da forma pública da F13.4.
- [ ] **Step 1: Escrever o teste que falha**

```dart
test('selo do vetor do 01 §8.2 confere', () async {
  final r = await refazerSorteio(DadosVerificacao.fromJson(vetorListaV1)); // canonica do §8.2
  expect(r.seloConfere, isTrue);
  expect(r.codigoCalculado, 'C028-3EBE');
});
test('uma dezena trocada na canônica derruba o selo', () async {
  final r = await refazerSorteio(DadosVerificacao.fromJson(vetorListaV1ComDezenaTrocada));
  expect(r.seloConfere, isFalse);
});
test('semente diferente da comprometida não confere', () async {
  final r = await refazerSorteio(DadosVerificacao.fromJson(vetorSementeTrocada));
  expect(r.compromissoConfere, isFalse);
});
test('surpresinha refeita é igual aos jogos selados', () async {
  final r = await refazerSorteio(DadosVerificacao.fromJson(vetorSurpresinhaF01));
  expect(r.jogos.every((j) => j.igual), isTrue);
});
```

- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/dominio/verificacao/refazer_sorteio_test.dart` → FAIL.
- [ ] **Step 3: Implementar** `compromisso.dart` e `refazer_sorteio.dart`.
- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter test test/dominio/verificacao` → `All tests passed!`
- [ ] **Step 5: Commit** — `git commit -m "feat(f13): refazer o sorteio em dart"`

---

### Tarefa F13.7: Tela F04 — Transparência com seções Caixa e Histórico

**Files:**
- Create: `app/lib/funcionalidades/transparencia/dados/transparencia_repositorio.dart`
- Create: `app/lib/funcionalidades/transparencia/estado/transparencia_providers.dart`
- Create: `app/lib/funcionalidades/transparencia/telas/tela_f04_transparencia.dart`
- Create: `app/lib/funcionalidades/transparencia/telas/secao_caixa.dart`
- Create: `app/lib/funcionalidades/transparencia/telas/secao_historico.dart`
- Modify: `app/lib/rotas.dart` (`/bolao/:id/transparencia`, `/bolao/:id/caixa`, `/bolao/:id/historico` abrindo F04 na seção)
- Test: `app/test/funcionalidades/transparencia/tela_f04_transparencia_test.dart`

**Interfaces:**
- Consumes: `ler_transparencia` (F13.1–F13.2), `ler_historico` (F13.3), `cobrar_fotos_organizador` (F10), `supabase.storage.createSignedUrl` para miniaturas (políticas da F10), rota `/bolao/:id/denuncia` (X20).
- Produces:
  - `class Transparencia` (`fromJson`), `class Historico`.
  - `class TransparenciaRepositorio { Future<Transparencia> ler(String bolaoId); Future<Historico> historico(String bolaoId, {int? antesSeq}); Future<String> urlFoto(String caminho); }`.
  - `enum SecaoF04 { topo, caixa, historico }`; `TelaF04Transparencia(bolaoId, {SecaoF04 secao = SecaoF04.topo})` que rola até a seção pedida.
- Regras de tela (02 §F04): faixa vermelha "Registro não declarado" no topo quando o alerta vem verdadeiro; "Rateio atrasado" e "N repasses atrasados" quando houver; linha do tempo com horários do servidor; galeria com a nota "Código do bilhete borrado para participantes. Cada foto tem hash e horário do servidor."; foto em tela cheia com hash, horário e situação do carimbo; foto atrasada com selo vermelho; `Cobrar o organizador` para participante a partir de 31/12 12:00 sem fotos; `Algo não bate? Avisar`; seção Caixa com totais e linhas; seção Histórico com "Carregar mais" e hash curto de cada evento; erro de miniatura com `Recarregar foto`.
- [ ] **Step 1: Escrever o teste que falha** — (a) `registro_nao_declarado: true` mostra "Registro não declarado"; (b) rota `/bolao/b1/caixa` abre F04 com a seção "Caixa do bolão" visível; (c) histórico com `proximo_antes_seq` mostra `Carregar mais` e, ao tocar, pede `historico(antesSeq: …)`; (d) caixa mostra `R$ 900,00` de entradas para `entradas_ct = 90000`; (e) falha ao obter URL mostra `Recarregar foto`.
- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/funcionalidades/transparencia` → FAIL.
- [ ] **Step 3: Implementar** repositório, providers, tela, seções e rotas.
- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- [ ] **Step 5: Commit** — `git commit -m "feat(f13): tela F04 transparencia com caixa e historico"`

---

### Tarefa F13.8: Tela F05 — Verificação pública (`/v/:codigo` e `/verificar`)

**Files:**
- Create: `app/lib/funcionalidades/verificacao/dados/verificacao_repositorio.dart`
- Create: `app/lib/funcionalidades/verificacao/telas/tela_f05_verificacao.dart`
- Create: `app/lib/funcionalidades/verificacao/telas/bloco_refaca_sorteio.dart`
- Modify: `app/lib/rotas.dart` (`/v/:codigo` e `/verificar`, sem exigir sessão)
- Test: `app/test/funcionalidades/verificacao/tela_f05_verificacao_test.dart`

**Interfaces:**
- Consumes: Edge `verificar_cota` e `verificar_lista` (F13.5) por `functions.invoke` com a chave pública; `refazerSorteio`, `DadosVerificacao` (F13.6).
- Produces:
  - `class VerificacaoRepositorio { Future<DadosVerificacao> porCota(String codigo); Future<RespostaSelo> porSelo(String codigo, {String? hashHex}); }`; `RespostaSelo` = dados ou lista de opções quando ambíguo.
  - `TelaF05Verificacao({String? codigo})` — com código: selo "Esta cota é verdadeira" e situação ("paga e incluída nos jogos", "reservada — não válida até o pagamento", "ficou de fora no fim do prazo de confirmação", "Esta cota não está ativa"), número da cota "7 de 36", "36 cotas pagas" (só contagem), código da lista, fotos recebidas antes do sorteio (D-15), faixa "Registro não declarado" quando houver, nota "Sem telefone, valores nem fotos dos bilhetes". Sem código (`/verificar`): campo para código de cota ou de selo; ambiguidade mostra as opções com hash completo para escolher.
  - `BlocoRefacaSorteio(dados)` — "Refaça o sorteio você mesmo": mostra o compromisso e a data em que foi publicado, a semente revelada, botão `Refazer sorteio` que roda `refazerSorteio` no navegador e mostra "A semente é a mesma prometida em DD/MM", "Igual ao jogo 03 da lista selada" por jogo e "O selo confere: C028-3EBE"; qualquer falha aparece como "Não confere" em vermelho. Antes do selo: "A semente será revelada quando a lista for selada."
- [ ] **Step 1: Escrever o teste que falha** — (a) 404 mostra "Código não encontrado. Confira se digitou certo."; (b) situação `inativa` mostra "Esta cota não está ativa" e não mostra o selo verde; (c) nenhum texto da tela contém o nome do titular do fixture; (d) `Refazer sorteio` com o vetor do §8.2 mostra "O selo confere: C028-3EBE"; (e) resposta ambígua mostra duas opções e, ao escolher, chama `porSelo(…, hashHex: …)`; (f) `registro_nao_declarado: true` mostra "Registro não declarado".
- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/funcionalidades/verificacao` → FAIL.
- [ ] **Step 3: Implementar** repositório, tela, bloco e rotas públicas.
- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- [ ] **Step 5: Commit** — `git commit -m "feat(f13): tela F05 verificacao publica com refaca o sorteio"`

---

### Tarefa F13.9: Dados da prévia Open Graph de `/v/CODIGO`

**Files:**
- Modify: `supabase/functions/verificar_cota/index.ts` (resposta de prévia quando `?formato=previa`)
- Create: `supabase/functions/verificar_cota/previa.ts`
- Test: `supabase/functions/verificar_cota/previa_test.ts`

**Interfaces:**
- Consumes: `verificar_cota` (F13.5); contrato de prévia da F05 (`gerar_previa_convite` devolve `{titulo, descricao, imagem_url}`), que a Pages Function da F17.6 também usa para `/v`.
- Produces: `previaVerificacao(dados: DadosPublicos | null, urlPublica: string): { titulo: string; descricao: string; imagem_url: string }` — `titulo` "Cota verificada · Cota Certa" ou "Código não encontrado · Cota Certa"; `descricao` "Cota 7 de 36 · paga e incluída nos jogos · lista C028-3EBE" (sem nome, telefone ou valor); `imagem_url` = `<urlPublica>/og/verificacao.png`. `GET verificar_cota?codigo=…&formato=previa` → `200` com esse JSON (também para código inexistente, com o título de não encontrado), `Cache-Control: public, max-age=60`. A injeção das metatags no HTML e o escape são da Pages Function `hospedagem/functions/v/[codigo].ts` (F17.6, Cloudflare Pages, reconciliação item 25).
- [ ] **Step 1: Escrever o teste que falha** — (a) `previaVerificacao` de cota paga tem `descricao` com "paga e incluída nos jogos" e o JSON não contém o nome do titular nem do bolão do fixture; (b) `null` gera `titulo` "Código não encontrado · Cota Certa".
- [ ] **Step 2: Rodar e ver falhar** — `deno test supabase/functions/verificar_cota` → FAIL.
- [ ] **Step 3: Implementar `previaVerificacao`** e o ramo `formato=previa`.
- [ ] **Step 4: Rodar e ver passar** — `deno test supabase/functions/verificar_cota` → `ok | 2 passed | 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat(f13): previa open graph da verificacao publica"`

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful.` (arquivos `F13_*.test.sql`).
- `deno test supabase/functions/_shared/infra/verificacao_publica_test.ts supabase/functions/verificar_cota` → `ok | 4 passed | 0 failed`.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`.
- Ensaio local: abrir `/v/<token>` numa janela anônima mostra "Esta cota é verdadeira", a contagem de pagos sem nomes, e `Refazer sorteio` mostra "O selo confere"; um participante abre F04, vê a linha do tempo, o caixa fechando com as linhas e o histórico com `hash_anterior` igual ao `hash` do evento anterior.

## Riscos e pontos de atenção

- O "Refaça o sorteio" só reproduz os jogos de surpresinha se a F08 gravar, para cada lista, o `contexto`, a `quantidade` e as ordens dos jogos gerados; jogos do ranking e manuais aparecem com a origem, sem replay. Conferir com a F08 antes de começar a F13.4.
- `compromissoSemente` em Dart não está na lista do port do plano mestre; é acrescentado aqui e precisa usar o mesmo vetor da F01 para não divergir do TypeScript.
- O limitador de consultas por IP é o da F05 (`interno.consumir_limite`); não criar outro.
- O selo é calculado no banco pela F08; se a `canonica` gravada pela F08 não for byte a byte a saída de `interno.canonico_lista_v1`, a verificação pública falha. O teste da F13.4 confere o `digest`.
- A canônica publicada inclui o `custo_ct` dos jogos (necessário para refazer o selo); "sem valores" na F05 vale para o valor da cota e do prêmio, não para o custo dos jogos.
- `ler_historico` é um nome novo (o 01 só tem `ler_transparencia`); a seção continua dentro da F04, como manda a D-13.7.
