# F12 — Rateio e prêmio: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Objetivo:** mostrar ao grupo a estimativa do prêmio (bruto menos a alíquota da configuração, rotulada "estimativa"), fazer o rateio final sobre o líquido que o organizador informa ter recebido, com centavos pelo maior resto, e acompanhar cada repasse até o "Recebi" e o encerramento do bolão.

**Depende de:** F11 (`resultado` oficial, `conferencia_jogo`, bolão `sorteado`), F01 (`estimarRateio`, `ratearLiquido`, `distribuirMaiorResto`), F08 (`fechamento`, `cota_elegivel`), F10 (`arquivo`, `autorizar_upload`), F05 (`participante_privado`, cifragem dos campos `*_cifrado`), F14.1 (`interno.enfileirar_aviso`, `interno.enfileirar_aviso_membros`).

**Entrega:** tabelas `rateio`, `premio_cota`, `premio_participante`; RPCs `calcular_rateio` e `encerrar_bolao` (internas), `confirmar_rateio`, `ler_rateio`, `salvar_chave_premio`, `ler_repasses`, `declarar_repasse`, `confirmar_recebimento`, `contestar_repasse`; Edge `processar_rateio`; tarefas pg_cron de estimativa, lembretes, escalada e encerramento; telas G03, G04, G05 e G06.

**Decisões aplicadas:** D-13.25 (o app não calcula o IR: estimativa = bruto − `aliquota_ir_bp`, rotulada "estimativa"; rateio final pelo líquido informado), D-13.21 e D-13.26 (maior resto, desempate pelo número da cota, soma fecha com o líquido; texto "centavos pelo maior resto, desempate pelo número da cota"), D-13.29 (5 dias contados de `rateado`; co-organizador só aviso e contato), D-13.30 (prêmio ao titular no momento do sorteio), D-13.4 (rateio bloqueado com `registro_nao_declarado_em`), D-05 (prêmio só dos jogos registrados), D-14.1 (L-15 sem prêmio encerra direto; L-17 encerra após N dias sem "Recebi"; L-45 valor e comprovante do resgate visíveis ao grupo; L-49 chave visível só ao organizador e ao próprio; L-50 "Não recebi" não é decidido pelo app; L-38 lembretes do prazo de 90 dias), D-14.7 (organizador que não confirma o rateio recebe lembretes).

**Telas:** G03 (`/bolao/:id/rateio`, inclui o guia de prêmio alto T47), G04 (`/bolao/:id/pagar-premios`), G05 (`/bolao/:id/meu-premio`), G06 (`/bolao/:id/encerrado`).

**Convenções da reconciliação (plano mestre, valem sobre o texto abaixo):**
- Funções `security definer` com `set search_path = ''` e objetos qualificados (`public.`, `interno.`); as chamáveis pelo app levam o comentário `rpc:autenticado` (`confirmar_rateio`, `ler_rateio`, `salvar_chave_premio`, `ler_repasses`, `declarar_repasse`, `confirmar_recebimento`, `contestar_repasse`).
- Papel do bolão: `coorganizador`.
- Avisos só por `interno.enfileirar_aviso(...)` / `interno.enfileirar_aviso_membros(...)` (F14.1), na mesma transação e depois de `registrar_evento`; nenhum insert direto em `notificacao`. Tipos fora do catálogo da F14 (`repasse_contestado`, `chave_premio_pendente`, `rateio_pendente`, `prazo_resgate`, `bolao_encerrado`) entram em `modelo_aviso` na própria migração (`insert ... on conflict do nothing`).
- Testes de banco: apoio comum no esquema `testes` (F02); cenários desta fase em `supabase/tests/database/_apoio/F12_cenarios.psql` (inclui `_apoio/F11_cenarios.psql` com `\ir`), incluídos com `\ir`.
- Migrações `supabase/migrations/12NN_<assunto>.sql`.
- O sorteio da Virada é em 31/12/2026; `resgate_ate` = 31/12/2026 + 90 dias = 31/03/2027.
- `politicas_prazo.encerrar_sem_recebi_dias` = 15 e atraso do rateio nunca confirmado avisa a partir de 5 dias (reconciliação, item 23).

## Foco de revisão

- Líquido informado diferente da estimativa sem justificativa: recusar (`justificativa_obrigatoria`); com justificativa, a diferença fica visível a todos.
- Cota transferida antes do sorteio: o prêmio vai ao novo titular; o titular antigo não aparece em "Quem recebe quanto".
- Participante com várias cotas: um repasse só, com a soma das parcelas (cotas 1 e 3 → 67 no caso de 100 centavos).
- O organizador não pode tocar "Recebi" pelo participante; o participante não pode declarar envio.
- Encerramento: nunca com repasse `contestado`; nunca antes de N dias para quem não tocou "Recebi".

---

### Tarefa F12.1: Tabelas do rateio e verificação do maior resto no banco

**Files:**
- Create: `supabase/migrations/1201_rateio.sql`
- Create: `supabase/tests/database/_apoio/F12_cenarios.psql` (inclui `_apoio/F11_cenarios.psql` e acrescenta `testes.cotas_peso1(n)`)
- Test: `supabase/tests/database/F12_rateio_tabelas.test.sql`

**Interfaces:**
- Consumes: `public.bolao`, `public.cota`, `public.participante`, `public.fechamento` (F02/F05/F08), `public.resultado` (F11), `public.arquivo` (F10). Fábrica `testes.cenario_bolao` (F11.1, em `_apoio/F11_cenarios.psql`).
- Produces:
  - `public.rateio (id uuid pk, bolao_id uuid, resultado_id uuid, fechamento_id uuid, versao int, estado text check in ('estimado','calculado','confirmado','substituido'), metodo text check in ('estimativa','liquido_informado'), bruto_ct bigint null, ir_ct bigint null, liquido_est_ct bigint null, recebido_ct bigint null, diferenca_ct bigint null, justificativa text null, comprovante_id uuid null, estimativa_incompleta bool default false, criado_em timestamptz, confirmado_em timestamptz null)`; `unique (bolao_id, versao)`; índice único parcial `(bolao_id) where estado = 'confirmado'`. Colunas novas em relação ao 01: `estimativa_incompleta`, `criado_em`, `confirmado_em` (início dos 5 dias, D-13.29).
  - `public.premio_cota (rateio_id uuid, cota_id uuid, cota_numero int, titular_id uuid, valor_ct bigint, ordem_resto int)`; `primary key (rateio_id, cota_id)`.
  - `public.premio_participante (id uuid pk, rateio_id uuid, participante_id uuid, valor_ct bigint, estado text check in ('a_pagar','enviado','recebido','contestado'), enviado_em timestamptz null, recebido_em timestamptz null, pix_versao int null, comprovante_id uuid null, declarado_por uuid null, nao_confirmado_pelo_participante bool default false, contestacao_motivo text null)`; `unique (rateio_id, participante_id)`; índice `(estado) where estado in ('a_pagar','enviado','contestado')`.
  - `interno.ratear_maior_resto_sql(p_total_ct bigint, p_cotas jsonb) returns table (cota_id uuid, valor_ct bigint, ordem_resto int)` — `p_cotas = [{"cota_id","numero","peso"}]`; mesma regra do §8.4 com `div`/`mod` inteiros e ordem por resto decrescente e número crescente. Usado só para conferir o que a Edge calculou.
  - RLS ligada, sem escrita direta; `premio_participante` fora da publicação Realtime.

- [ ] **Step 1: Escrever o teste que falha**

```sql
begin;
\ir _apoio/F12_cenarios.psql
select plan(4);
-- exemplo da Virada: 83.999 em 36 cotas
select results_eq($$ select valor_ct, count(*) from interno.ratear_maior_resto_sql(83999, testes.cotas_peso1(36)) group by 1 order by 1 $$,
  $$ values (2333::bigint, 25::bigint), (2334::bigint, 11::bigint) $$);
select is((select max(c.numero) from interno.ratear_maior_resto_sql(83999, testes.cotas_peso1(36)) r
           join jsonb_to_recordset(testes.cotas_peso1(36)) c(cota_id uuid, numero int, peso int) using (cota_id)
           where r.valor_ct = 2334), 11, 'cotas 1 a 11 recebem 2.334');
select is((select array_agg(valor_ct order by c.numero) from interno.ratear_maior_resto_sql(100, testes.cotas_peso1(3)) r
           join jsonb_to_recordset(testes.cotas_peso1(3)) c(cota_id uuid, numero int, peso int) using (cota_id)),
  '{34,33,33}'::bigint[], 'empate resolvido pelo número da cota');
select is((select sum(valor_ct) from interno.ratear_maior_resto_sql(0, testes.cotas_peso1(36))), 0::numeric);
select * from finish();
rollback;
```

- [ ] **Step 2: Rodar e ver falhar** — `supabase db reset && supabase test db` → FAIL (`function interno.ratear_maior_resto_sql does not exist`).
- [ ] **Step 3: Implementar `1201_rateio.sql`** e `testes.cotas_peso1(n)` em `_apoio/F12_cenarios.psql`.
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f12): tabelas do rateio e conferencia do maior resto"`

---

### Tarefa F12.2: `calcular_rateio` (estimativa e líquido informado)

**Files:**
- Create: `supabase/migrations/1202_calcular_rateio.sql`
- Test: `supabase/tests/database/F12_calcular_rateio.test.sql`

**Interfaces:**
- Consumes: `public.travar_bolao`, `public.config_vigente`, `public.registrar_evento` (F02); `conferencia_jogo`, `resultado` (F11); `cota_elegivel` (F08); `ajuste_cota` (F06, para tirar cota reembolsada); `interno.ratear_maior_resto_sql` (F12.1).
- Produces:
  - `interno.ler_entrada_rateio(p_bolao_id uuid) returns jsonb` = `{"bolao_id", "resultado_id", "fechamento_id", "aliquota_ir_bp", "faixas": {…do resultado oficial…}, "contagens": {"sena","quina","quadra"} (só `vale_para_premio`), "cotas": [{"cota_id","numero","peso","titular_id"}]}`. `titular_id` = titular atual da cota, que é o do sorteio porque `transferir_cota` recusa a partir de `sorteado` (D-13.30). Cotas elegíveis do fechamento, menos as com devolução de desistência registrada.
  - `interno.calcular_rateio(p_bolao_id uuid, p_resultado_id uuid, p_metodo text, p_calculo jsonb, p_ator_id uuid default null) returns public.rateio` — execute só `service_role`. `p_calculo` = `{"bruto_ct", "ir_ct", "liquido_est_ct", "recebido_ct", "justificativa", "comprovante_id", "estimativa_incompleta", "parcelas": [{"cota_id","valor_ct","ordem_resto"}]}`.
- Regras:
  - `travar_bolao`; estado `sorteado` (`estado_invalido`); `registro_nao_declarado_em` preenchido → `registro_nao_declarado` (D-13.4); `p_resultado_id` tem de ser o `oficial` corrente (`resultado_nao_oficial`); sem cotas elegíveis → `sem_cotas_elegiveis` e abre pendência (L-15 / §8.4).
  - `estimativa`: grava versão `estimado`; `bruto_ct`, `ir_ct`, `liquido_est_ct` como vieram; se faixa `base = liquido`, `ir_ct = 0`. Evento `rateio_calculado`. Versões `estimado` anteriores do mesmo bolão → `substituido`. Mesmo `resultado_id` e mesmos valores → devolve a existente (idempotente).
  - `liquido_informado`: exige `p_ator_id` organizador do bolão (`sem_permissao`; co-organizador também recebe `sem_permissao`), `comprovante_id` de arquivo do próprio bolão (`comprovante_obrigatorio`), e `justificativa` quando `recebido_ct` difere de `liquido_est_ct` da última estimativa (`justificativa_obrigatoria`). Grava `diferenca_ct = recebido_ct − liquido_est_ct`. Confere as parcelas contra `interno.ratear_maior_resto_sql(recebido_ct, cotas)`: qualquer diferença → `rateio_inconsistente`. Versão `calculado`; anteriores `calculado` → `substituido`. Evento `rateio_calculado` com `{"metodo":"liquido_informado","recebido_ct","diferenca_ct"}`.

- [ ] **Step 1: Escrever o teste que falha** — casos: (a) bolão `montado` com `registro_nao_declarado_em` → `throws_ok … 'registro_nao_declarado'`; (b) estimativa com bruto 120.000 e alíquota 3000 → linha `estimado` com `ir_ct = 36000`, `liquido_est_ct = 84000`; (c) líquido 83.999 com estimativa 84.000 sem justificativa → `justificativa_obrigatoria`; (d) com justificativa "Tarifa do banco" → `diferenca_ct = -1` e 36 linhas em `premio_cota` somando 83.999; (e) parcelas adulteradas (cota 12 com 2.334 e cota 11 com 2.333) → `rateio_inconsistente`; (f) co-organizador como `p_ator_id` → `sem_permissao`; (g) cota com desistência reembolsada fica fora de `ler_entrada_rateio`.
- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` → FAIL (`function interno.calcular_rateio does not exist`).
- [ ] **Step 3: Implementar** `interno.ler_entrada_rateio` e `interno.calcular_rateio`.
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f12): calcular_rateio com estimativa e liquido informado"`

---

### Tarefa F12.3: Edge `processar_rateio`

**Files:**
- Create: `supabase/functions/processar_rateio/index.ts`
- Create: `supabase/functions/processar_rateio/rateio.ts`
- Modify: `supabase/functions/autorizar_upload/index.ts` (categorias `comprovante_resgate` e `comprovante_repasse`)
- Test: `supabase/functions/processar_rateio/rateio_test.ts`

**Interfaces:**
- Consumes: `estimarRateio(brutoCt, aliquotaBp, cotas): RateioCalculado` e `ratearLiquido(liquidoCt, cotas): RateioCalculado` de `_shared/dominio/rateio.ts` (F01); `interno.ler_entrada_rateio`, `interno.calcular_rateio` (F12.2); token das tarefas (cron) ou JWT do organizador.
- Produces (`rateio.ts`):
  - `brutoDasFaixas(faixas: Faixas, contagens: Contagens): { brutoCt: number | null; base: "bruto" | "liquido"; incompleta: boolean }` — soma `contagem × valor_ct` das faixas com contagem > 0; faixa premiada sem `valor_ct` → `brutoCt: null`, `incompleta: true`; todas `base = "liquido"` → base líquido.
  - `montarEstimativa(entrada: EntradaRateio): CalculoRpc` — usa `estimarRateio` com `aliquotaBp = 0` quando a base é líquida (não aplica IR de novo).
  - `montarFinal(entrada: EntradaRateio, recebidoCt: number, comprovanteId: string, justificativa: string | null, liquidoEstCt: number | null): CalculoRpc` — usa `ratearLiquido`.
  - `index.ts`: `POST {bolao_id, modo: "estimativa"}` com token das tarefas; `POST {bolao_id, modo: "liquido", recebido_ct, comprovante_id, justificativa}` com JWT do organizador (o `p_ator_id` vem do JWT). Erros das RPCs → `409 {"codigo"}`.
  - `autorizar_upload`: `comprovante_resgate` (organizador; leitura por todos os membros, L-45) e `comprovante_repasse` (organizador; leitura pelo organizador e pelo participante do repasse).

- [ ] **Step 1: Escrever o teste que falha**

```ts
import { assertEquals } from "jsr:@std/assert";
import { brutoDasFaixas, montarEstimativa, montarFinal } from "./rateio.ts";

const faixas = { quina: { ganhadores: 10, valor_ct: 40_000, base: "bruto" }, quadra: { ganhadores: 100, valor_ct: 1_000, base: "bruto" } };
Deno.test("bruto = contagem × valor unitário das faixas", () => {
  assertEquals(brutoDasFaixas(faixas, { sena: 0, quina: 2, quadra: 40 }), { brutoCt: 120_000, base: "bruto", incompleta: false });
});
Deno.test("faixa premiada sem valor deixa a estimativa incompleta", () => {
  assertEquals(brutoDasFaixas({ quina: { ganhadores: 1, valor_ct: null, base: "bruto" } }, { sena: 0, quina: 1, quadra: 0 }).incompleta, true);
});
Deno.test("estimativa 120.000 com 30% → IR 36.000 e líquido 84.000", () => {
  const c = montarEstimativa(entradaCom({ faixas, contagens: { sena: 0, quina: 2, quadra: 40 }, cotas: 36 }));
  assertEquals([c.bruto_ct, c.ir_ct, c.liquido_est_ct], [120_000, 36_000, 84_000]);
});
Deno.test("fonte líquida não aplica IR de novo", () => {
  const liq = { quina: { ganhadores: 1, valor_ct: 84_000, base: "liquido" } };
  assertEquals(montarEstimativa(entradaCom({ faixas: liq, contagens: { sena: 0, quina: 1, quadra: 0 }, cotas: 36 })).liquido_est_ct, 84_000);
});
Deno.test("final 83.999 em 36 cotas soma exato", () => {
  const c = montarFinal(entradaCom({ faixas, contagens: { sena: 0, quina: 2, quadra: 40 }, cotas: 36 }), 83_999, "arq1", "Tarifa", 84_000);
  assertEquals(c.parcelas.reduce((s, p) => s + p.valor_ct, 0), 83_999);
  assertEquals(c.parcelas.filter((p) => p.valor_ct === 2_334).length, 11);
});
```

- [ ] **Step 2: Rodar e ver falhar** — `deno test supabase/functions/processar_rateio` → FAIL (`Module not found "./rateio.ts"`).
- [ ] **Step 3: Implementar** `rateio.ts`, `index.ts` e as duas categorias em `autorizar_upload`.
- [ ] **Step 4: Rodar e ver passar** — `deno test supabase/functions/processar_rateio` → `ok | 5 passed | 0 failed`.
- [ ] **Step 5: Commit** — `git commit -m "feat(f12): edge processar_rateio com estimativa e rateio final"`

---

### Tarefa F12.4: `confirmar_rateio`

**Files:**
- Create: `supabase/migrations/1203_confirmar_rateio.sql`
- Test: `supabase/tests/database/F12_confirmar_rateio.test.sql`

**Interfaces:**
- Consumes: `interno.calcular_rateio` (F12.2), `public.exigir_papel`, `public.registrar_evento`, `public.executar_idempotente` (F02), `interno.enfileirar_aviso` (F14.1).
- Produces: `public.confirmar_rateio(p_bolao_id uuid, p_rateio_id uuid, p_chave text) returns public.rateio` — `security definer`, execute para `authenticated`.
- Regras:
  - `travar_bolao`; `exigir_papel(p_bolao_id, '{organizador}')`; estado `sorteado` (`estado_invalido`); `registro_nao_declarado` (D-13.4); rateio do bolão em `calculado` com `metodo = liquido_informado` (`rateio_nao_calculado`); `resultado_id` do rateio = oficial corrente (`resultado_retificado`).
  - Soma das parcelas = `recebido_ct`, conferida de novo na transação (`rateio_inconsistente`).
  - Rateio → `confirmado`, `confirmado_em = now()`; bolão → `rateado`.
  - Cria `premio_participante` agrupando `premio_cota` pelo `titular_id` (D-13.30): estado `a_pagar`; parcela total 0 nasce `recebido` (líquido 0: fluxo sem repasse, §8.4).
  - Evento `rateio_confirmado` com `{"recebido_ct","diferenca_ct","cotas","participantes"}`; aviso a cada participante premiado por `interno.enfileirar_aviso(titular, 'rateio_publicado', bolao_id, 'rateio:<id>:publicado')`; Broadcast.
  - Idempotência por `executar_idempotente(p_chave, 'confirmar_rateio:' || p_bolao_id)`: repetição devolve o rateio confirmado.

- [ ] **Step 1: Escrever o teste que falha** — casos: (a) participante chama → `sem_permissao`; (b) 3 cotas, titular A com cotas 1 e 3, líquido 100 → `premio_participante` de A = 67 e de B = 33, bolão `rateado`, `confirmado_em` preenchido; (c) cota 2 transferida de B para C antes do sorteio → `premio_participante` de C = 33 e nenhuma linha para B; (d) segunda chamada com a mesma chave → mesma linha, um evento `rateio_confirmado`; (e) resultado retificado depois do cálculo → `resultado_retificado`; (f) líquido 0 → linhas `recebido` com valor 0.
- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` → FAIL (`function public.confirmar_rateio does not exist`).
- [ ] **Step 3: Implementar `public.confirmar_rateio`.**
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f12): confirmar_rateio pelo liquido informado"`

---

### Tarefa F12.5: `ler_rateio` (projeção de G03 e G05)

**Files:**
- Create: `supabase/migrations/1204_ler_rateio.sql`
- Test: `supabase/tests/database/F12_ler_rateio.test.sql`

**Interfaces:**
- Consumes: tabelas da F12.1; `config_vigente` (`limite_resgate_ct`, `prazo_resgate_dias`, `politicas_prazo`).
- Produces: `public.ler_rateio(p_bolao_id uuid) returns jsonb` — membros (`organizador`, `coorganizador`, `participante`).

```json
{"estagio": "estimado|oficial|recebido", "bloqueio": null | "registro_nao_declarado",
 "faixas_premiadas": [{"faixa":"quina","quantidade":2,"valor_unitario_ct":40000}],
 "bruto_ct": 120000, "ir_ct": 36000, "liquido_est_ct": 84000, "estimativa_incompleta": false,
 "recebido_ct": null, "diferenca_ct": null, "justificativa": null, "comprovante_id": null,
 "cotas_elegiveis": 36, "regra": "centavos pelo maior resto, desempate pelo número da cota",
 "por_participante": [{"nome_curto":"Ana P.","cotas":2,"valor_ct":4667}],
 "meu_premio": null | {"premio_participante_id","valor_ct","cotas","estado","enviado_em","recebido_em",
                       "comprovante_id","chave_mascara","atrasado": false,"nao_confirmado_pelo_participante": false},
 "guia_premio_alto": false, "resgate_ate": "2027-03-31", "confirmado_em": null, "dias_para_atraso": 5}
```

- Regras: `estagio` = `recebido` com rateio `confirmado`; `oficial` com estimativa sobre faixas completas; `estimado` com faixas incompletas ou sem rateio. Antes da confirmação, `por_participante` vem da estimativa (`estimarRateio`) e o app rotula "estimativa". `guia_premio_alto` = bruto ou recebido acima de `limite_resgate_ct` (T47). `resgate_ate` = data do sorteio + `prazo_resgate_dias` (90). `atrasado` = `a_pagar` e `now() > confirmado_em + prazo_repasse_dias` (padrão 5, D-13.29). Bloqueio D-13.4: `bloqueio = 'registro_nao_declarado'` e listas vazias. `por_participante` só com nome curto (LGPD).
- [ ] **Step 1: Escrever o teste que falha** — (a) visitante → `sem_permissao`; (b) cenário estimado de 120.000 → `ir_ct = 36000`, `estagio = 'oficial'`; (c) depois de confirmar 83.999 → `estagio = 'recebido'` e `meu_premio.valor_ct` da cota do perfil logado; (d) `confirmado_em` 6 dias atrás com repasse `a_pagar` → `atrasado = true`; (e) bolão com `registro_nao_declarado_em` → `bloqueio = 'registro_nao_declarado'`; (f) nenhum campo de telefone ou chave completa no JSON (`ok(ler_rateio(...)::text !~ '\+55')`).
- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` → FAIL.
- [ ] **Step 3: Implementar `public.ler_rateio`.**
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f12): leitura do rateio por papel"`

---

### Tarefa F12.6: Chave do prêmio e lista de repasses

**Files:**
- Create: `supabase/migrations/1205_chave_premio_repasses.sql`
- Test: `supabase/tests/database/F12_chave_repasses.test.sql`

**Interfaces:**
- Consumes: `public.participante_privado.pix_premio_cifrado`, `versao_pix` (F05) e o mesmo par de funções de cifragem que a F05 usa para `contato_cifrado` (chave no Vault, D-11).
- Produces:
  - `public.salvar_chave_premio(p_bolao_id uuid, p_tipo text, p_chave text) returns jsonb` → `{"chave_mascara","versao_pix"}`. Só o próprio participante do bolão (`sem_permissao`). `p_tipo` em `cpf`, `telefone`, `email`, `aleatoria`; validação de formato por tipo (`chave_invalida`). Grava cifrado, incrementa `versao_pix`. Evento `chave_premio_salva` sem a chave (só a máscara). Permitida até o encerramento.
  - `public.ler_repasses(p_bolao_id uuid) returns jsonb` — só organizador: `{"progresso": {"pagos": 12, "total": 36, "valor_pago_ct", "valor_total_ct"}, "itens": [{"premio_participante_id","nome_curto","telefone","cotas","valor_ct","estado","chave": null | {"tipo","valor"},"sem_chave": bool,"enviado_em","recebido_em","atrasado","contestacao_motivo"}]}`. O organizador vê a chave completa e o telefone (D-14.3, para pagar); co-organizador → `sem_permissao`.
- [ ] **Step 1: Escrever o teste que falha** — (a) participante salva chave aleatória → `chave_mascara` mostra só os 4 últimos caracteres; (b) CPF com 10 dígitos → `chave_invalida`; (c) organizador em `ler_repasses` vê a chave completa; (d) co-organizador → `sem_permissao`; (e) participante sem chave aparece com `sem_chave = true`; (f) `evento_auditoria.dados_publicaveis` do `chave_premio_salva` não contém a chave.
- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` → FAIL.
- [ ] **Step 3: Implementar** as duas RPCs.
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f12): chave pix do premio e lista de repasses"`

---

### Tarefa F12.7: Declarar repasse, "Recebi" e contestação

**Files:**
- Create: `supabase/migrations/1206_repasses.sql`
- Test: `supabase/tests/database/F12_repasses.test.sql`

**Interfaces:**
- Consumes: tabelas da F12.1; `public.registrar_evento`; `interno.enfileirar_aviso` (F14.1); `interno.encerrar_bolao` (F12.8, chamado ao fim de `confirmar_recebimento`; nesta tarefa um stub que só devolve `false`, trocado na F12.8).
- Produces:
  - `public.declarar_repasse(p_premio_participante_id uuid, p_comprovante_id uuid, p_chave text) returns public.premio_participante` — só organizador; estado `a_pagar` ou `contestado` → `enviado`; grava `enviado_em`, `pix_versao` corrente, `comprovante_id` (arquivo `comprovante_repasse` do bolão; `comprovante_obrigatorio`), `declarado_por`. Recusa se o rateio não usa o oficial corrente (`resultado_retificado`, bloqueio de repasse após retificação). Evento `premio_enviado`; aviso `premio_enviado` ao participante (referência `premio:<id>:enviado:<n>`).
  - `public.confirmar_recebimento(p_premio_participante_id uuid) returns public.premio_participante` — só o perfil do participante dono do repasse (`sem_permissao`; o organizador só confirma o próprio prêmio); estado `enviado` ou `contestado` → `recebido`, `recebido_em`. Repetição devolve a mesma linha sem novo evento. Evento `premio_recebido`; aviso `premio_recebido` ao organizador; chama `interno.encerrar_bolao(bolao_id)`.
  - `public.contestar_repasse(p_premio_participante_id uuid, p_motivo text) returns public.premio_participante` — só o dono; estado `enviado` → `contestado`; motivo de 5 a 500 caracteres (`motivo_invalido`). Evento `repasse_contestado` sem o texto do motivo; aviso `repasse_contestado` ao organizador (tipo novo em `modelo_aviso`, sem o texto do motivo; o organizador lê o motivo em G04). Não decide nada (L-50); o protocolo à equipe é o X20 (F15).
- [ ] **Step 1: Escrever o teste que falha** — (a) participante chama `declarar_repasse` → `sem_permissao`; (b) organizador declara sem comprovante → `comprovante_obrigatorio`; (c) organizador declara → `enviado`; organizador chama `confirmar_recebimento` do repasse de outro → `sem_permissao`; (d) participante toca "Recebi" duas vezes → um evento `premio_recebido`; (e) contestar com motivo "ok" → `motivo_invalido`; (f) contestar → `contestado`, organizador declara de novo com outro comprovante → `enviado`; (g) organizador também é participante premiado → pode declarar e confirmar o próprio.
- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` → FAIL.
- [ ] **Step 3: Implementar** as três RPCs.
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f12): repasses com recebi e contestacao"`

---

### Tarefa F12.8: Encerramento, lembretes, escalada e estimativa agendada

**Files:**
- Create: `supabase/migrations/1207_encerrar_e_cron.sql`
- Test: `supabase/tests/database/F12_encerrar_cron.test.sql`

**Interfaces:**
- Consumes: tudo acima; `pg_cron`, `pg_net`, token no Vault; `config_vigente().politicas_prazo` com as chaves `prazo_repasse_dias` (padrão 5) e `encerrar_sem_recebi_dias` (15, reconciliação item 23); `prazo_resgate_dias` (90).
- Produces:
  - `interno.encerrar_bolao(p_bolao_id uuid) returns boolean` — execute só `service_role` (e pelas RPCs desta fase). Trava o bolão. Encerra quando:
    - `sorteado` com resultado oficial aplicado e nenhuma contagem `vale_para_premio` > 0 (L-15); ou
    - `rateado`, nenhum repasse `contestado`, e todos `recebido` ou `enviado` com comprovante e `enviado_em + encerrar_sem_recebi_dias < now()` — esses ficam `nao_confirmado_pelo_participante = true` (L-17).
    - Senão devolve `false` sem efeito. Evento `bolao_encerrado` com `{"motivo": "sem_premio" | "todos_recebidos" | "prazo_sem_recebi"}`; aviso `bolao_encerrado` a todos por `interno.enfileirar_aviso_membros(..., array['participante','organizador','coorganizador'])`.
  - `interno.rotina_premios(p_agora timestamptz) returns jsonb` — diária (10h no fuso do concurso): (1) participante premiado sem chave → aviso `chave_premio_pendente`; (2) repasse `a_pagar` com `confirmado_em + prazo_repasse_dias` vencido → aviso ao participante "prêmio pendente" e ao co-organizador (só contato, D-13.29), uma vez por repasse; (3) bolão `sorteado` premiado sem rateio confirmado → lembrete ao organizador (D-14.7); (4) bolão `sorteado` sem rateio a 30, 15 e 5 dias de `resgate_ate` → lembrete ao organizador (L-38); (5) chama `encerrar_bolao` nos bolões elegíveis. Avisos por `interno.enfileirar_aviso` (tipos `chave_premio_pendente`, `premio_pendente`, `rateio_pendente`, `prazo_resgate`); a deduplicação é a da F14.1, com a data local na referência (ex.: `premio:<id>:pendente:<AAAA-MM-DD>`), e o aviso de atraso ao co-organizador usa referência sem data (uma vez por repasse).
  - `interno.boloes_para_estimar(p_limite int default 50) returns setof uuid` — bolões `sorteado`, premiados, sem `registro_nao_declarado_em`, sem rateio `estimado` para o resultado oficial corrente.
  - Jobs: `premios_rotina` (`0 13 * * *` UTC = 10h em São Paulo) e `rateio_estimar` (`*/2 * * * *`, chama a Edge `processar_rateio` com `modo: "estimativa"`).
- [ ] **Step 1: Escrever o teste que falha** — (a) bolão `sorteado` sem prêmio → `encerrar_bolao` = true, estado `encerrado`, motivo `sem_premio`; (b) `rateado` com um repasse `contestado` → false; (c) todos `recebido` → true; (d) um `enviado` há 16 dias com comprovante → true e `nao_confirmado_pelo_participante = true`; há 10 dias → false; (e) `rotina_premios` no 6º dia depois de `confirmado_em` cria um aviso ao co-organizador e, rodando de novo no mesmo dia, nenhum outro; (f) `boloes_para_estimar` ignora bolão com `registro_nao_declarado_em`.
- [ ] **Step 2: Rodar e ver falhar** — `supabase test db` → FAIL.
- [ ] **Step 3: Implementar** as três funções, trocar o stub da F12.7 e criar os jobs.
- [ ] **Step 4: Rodar e ver passar** — `supabase db reset && supabase test db` → `All tests successful.`
- [ ] **Step 5: Commit** — `git commit -m "feat(f12): encerramento, lembretes e escalada dos premios"`

---

### Tarefa F12.9: Tela G03 — Divisão do prêmio (com guia T47)

**Files:**
- Create: `app/lib/funcionalidades/rateio/dados/rateio_repositorio.dart`
- Create: `app/lib/funcionalidades/rateio/estado/rateio_providers.dart`
- Create: `app/lib/funcionalidades/rateio/telas/tela_g03_rateio.dart`
- Create: `app/lib/funcionalidades/rateio/telas/guia_premio_alto.dart`
- Modify: `app/lib/rotas.dart` (`/bolao/:id/rateio`)
- Test: `app/test/funcionalidades/rateio/tela_g03_rateio_test.dart`

**Interfaces:**
- Consumes: `chamarRpc`, `formatarCentavos` (F00); `ler_rateio`, `confirmar_rateio` (F12.4–F12.5); Edge `processar_rateio` modo `liquido` (F12.3); envio de arquivo pela Edge `autorizar_upload` (F10) com categoria `comprovante_resgate`.
- Produces:
  - `class RateioBolao` (`fromJson` do JSON da F12.5), `class MeuPremio`.
  - `class RateioRepositorio { Future<RateioBolao> ler(String bolaoId); Future<String> calcularFinal(String bolaoId, int recebidoCt, String comprovanteId, String? justificativa); Future<void> confirmar(String bolaoId, String rateioId, String chave); }` → `calcularFinal` devolve o `rateio_id` calculado.
  - `final rateioProvider = FutureProvider.family<RateioBolao, String>`.
  - `TelaG03Rateio(bolaoId)`: chips `Estimado | Oficial | Recebido`; card "De onde vem o dinheiro" com "IR retido (30%) — estimativa" e "Líquido — estimativa" até o estágio `recebido`, depois "Líquido recebido (informado pelo organizador)"; "Quem recebe quanto"; regra "centavos pelo maior resto, desempate pelo número da cota"; para o organizador no estágio `oficial`/`estimado`: campo `Valor recebido da Caixa` (reais → centavos), `Anexar comprovante de resgate` (aviso "Cubra os dados bancários antes de enviar. O grupo vê este comprovante."), justificativa obrigatória se o valor difere, botão `Confirmar rateio` que primeiro mostra a divisão calculada e depois confirma. Estado bloqueado: "Registro não declarado", sem valores por cota. `GuiaPremioAlto` quando `guia_premio_alto` (guardar o bilhete original, resgate em agência da Caixa, prazo até `resgate_ate`, consultar contador).
- [ ] **Step 1: Escrever o teste que falha** — widgets com repositório falso: (a) estágio `oficial` mostra o texto "estimativa" junto do IR e do líquido; (b) organizador digita 839,99 com estimativa 840,00 e sem justificativa → `Confirmar rateio` desabilitado e texto "Explique a diferença para o grupo."; (c) com justificativa e comprovante chama `calcularFinal(…, 83999, …)` e depois `confirmar`; (d) participante não vê o campo `Valor recebido da Caixa`; (e) bloqueio mostra "Registro não declarado" e nenhum `R$`; (f) `guia_premio_alto: true` mostra o guia.
- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/funcionalidades/rateio/tela_g03_rateio_test.dart` → FAIL.
- [ ] **Step 3: Implementar** modelo, repositório, provider, tela e guia.
- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- [ ] **Step 5: Commit** — `git commit -m "feat(f12): tela G03 divisao do premio"`

---

### Tarefa F12.10: Telas G04 (pagar prêmios) e G05 (meu prêmio)

**Files:**
- Create: `app/lib/funcionalidades/rateio/dados/repasses_repositorio.dart`
- Create: `app/lib/funcionalidades/rateio/telas/tela_g04_pagar_premios.dart`
- Create: `app/lib/funcionalidades/rateio/telas/tela_g05_meu_premio.dart`
- Modify: `app/lib/rotas.dart` (`/bolao/:id/pagar-premios`, `/bolao/:id/meu-premio`)
- Test: `app/test/funcionalidades/rateio/tela_g04_pagar_premios_test.dart`, `tela_g05_meu_premio_test.dart`

**Interfaces:**
- Consumes: `ler_repasses`, `declarar_repasse`, `salvar_chave_premio`, `confirmar_recebimento`, `contestar_repasse` (F12.6–F12.7), `ler_rateio` (F12.5); upload `comprovante_repasse` (F10); rota `/bolao/:id/denuncia` (X20, F15).
- Produces:
  - `class RepassesRepositorio { Future<Repasses> ler(String bolaoId); Future<void> declarar(String premioId, String comprovanteId, String chave); Future<String> salvarChave(String bolaoId, String tipo, String chave); Future<void> confirmarRecebimento(String premioId); Future<void> contestar(String premioId, String motivo); }`.
  - `TelaG04PagarPremios(bolaoId)` — barra "12 de 36 cotas pagas · R$ X de R$ L · 33%", abas `A pagar | Enviados | Confirmados`, `Copiar chave`, `Copiar valor`, `Marcar como pago · anexar comprovante`, `Pedir chave no WhatsApp` (sem chave), item atrasado com "Há mais de 5 dias", item contestado em vermelho com o motivo, aviso fixo "Você paga pelo seu banco. O Cota Certa não movimenta dinheiro." Sem botão de encerrar.
  - `TelaG05MeuPremio(bolaoId)` — valor em destaque (rótulo "estimativa" antes de `recebido`), "1 cota de 36", campo de chave Pix se não houver, linha do tempo (premiado → rateio divulgado → organizador recebeu + comprovante → organizador enviou + comprovante → confirme que recebeu), `Recebi`, `Não recebi` (formulário com motivo), faixa "Prêmio pendente há mais de 5 dias" com `Cobrar organizador`, contato do co-organizador e `Denunciar` quando `atrasado`, rodapé "O Cota Certa registra tudo, mas não decide disputas entre participantes."
- [ ] **Step 1: Escrever o teste que falha** — (a) G04 sem chave mostra `Pedir chave no WhatsApp` e não `Copiar chave`; (b) `Marcar como pago` sem arquivo não chama `declarar`; (c) G05 `atrasado: true` mostra "Prêmio pendente há mais de 5 dias" e `Denunciar`; (d) G05 `Recebi` chama `confirmarRecebimento` uma vez mesmo com dois toques rápidos; (e) G05 sem cota paga mostra "Só cotas pagas participam do rateio."
- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/funcionalidades/rateio` → FAIL.
- [ ] **Step 3: Implementar** repositório e telas.
- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- [ ] **Step 5: Commit** — `git commit -m "feat(f12): telas G04 e G05 de repasse"`

---

### Tarefa F12.11: Tela G06 — Bolão encerrado

**Files:**
- Create: `app/lib/funcionalidades/rateio/telas/tela_g06_encerrado.dart`
- Modify: `app/lib/rotas.dart` (`/bolao/:id/encerrado`)
- Test: `app/test/funcionalidades/rateio/tela_g06_encerrado_test.dart`

**Interfaces:**
- Consumes: `ler_rateio` (F12.5), `ler_resultado_bolao` (F11.8).
- Produces: `TelaG06Encerrado(bolaoId)` — resumo final: cotas pagas, valor apostado, jogos realizados, resultado, divisão ao centavo, "36 de 36 confirmaram" (ou "35 de 36 confirmaram · 1 não confirmado pelo participante"), código do selo, botão `Voltar ao início`. Sem prêmio: omite o bloco de rateio. Sem dossiê PDF, sem "Repetir este bolão" e sem reputação (D-10, L-51).
- [ ] **Step 1: Escrever o teste que falha** — (a) bolão sem prêmio não mostra "Divisão do prêmio"; (b) um repasse `nao_confirmado_pelo_participante` mostra "1 não confirmado pelo participante"; (c) não existe texto "Repetir este bolão" nem "Baixar dossiê".
- [ ] **Step 2: Rodar e ver falhar** — `cd app && flutter test test/funcionalidades/rateio/tela_g06_encerrado_test.dart` → FAIL.
- [ ] **Step 3: Implementar a tela e a rota.**
- [ ] **Step 4: Rodar e ver passar** — `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`
- [ ] **Step 5: Commit** — `git commit -m "feat(f12): tela G06 bolao encerrado"`

---

## Critério de pronto da fase

- `supabase db reset && supabase test db` → `All tests successful.` (arquivos `F12_*.test.sql`).
- `deno test supabase/functions/processar_rateio` → `ok | 5 passed | 0 failed`.
- `cd app && flutter analyze && flutter test` → `No issues found!` e `All tests passed!`.
- Ensaio local: bolão de 36 cotas `sorteado` com 2 quinas e 40 quadras; em até 2 minutos G03 mostra a estimativa (IR 36.000, líquido 84.000, rótulo "estimativa"); o organizador informa 83.999 com comprovante e justificativa e confirma; o bolão fica `rateado`, cotas 1–11 com 2.334 e 12–36 com 2.333; repasses declarados e "Recebi" de todos levam o bolão a `encerrado`.

## Riscos e pontos de atenção

- As chaves `prazo_repasse_dias` (5) e `encerrar_sem_recebi_dias` (15) em `politicas_prazo` foram fixadas pela reconciliação (itens 23 e 31); o Gava pode revisar. O seed da F02 (F02.5) já as traz e `interno.validar_config` exige as duas; a migração `1207` não as cria (a dona de `config_loteria` é a F02).
- O comprovante de resgate é visto pelo grupo (L-45); o app não borra dados bancários na imagem, só avisa o organizador para cobri-los.
- A soma conferida no banco (`ratear_maior_resto_sql`) duplica a regra do domínio de propósito; se a F01 mudar o desempate, os dois testes (Deno e pgTAP) com o vetor 83.999/36 quebram juntos.
- Retificação do resultado depois do rateio só bloqueia novos repasses (`resultado_retificado`) e alerta a equipe; o recálculo de um rateio já confirmado fica para a triagem (fora do MVP).
- "Atrasado" na transparência para rateio nunca confirmado (D-14.7): avisos a partir de 5 dias (reconciliação, item 23), usando `prazo_repasse_dias` contado da aplicação do resultado oficial.
